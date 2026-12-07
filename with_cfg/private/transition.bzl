load(":setting.bzl", "is_list_typed_write_only", "is_write_only", "validate_and_get_attr_name")
load(":utils.bzl", "is_label", "is_list", "is_string")

visibility("private")

# Uses less memory than a struct, which matters since there is one per setting and transition.
_SettingTransitionInfo = provider(fields = [
    "setting",
    "operation",
    "key",
    "attr_name",
    "write_only",
    "list_typed_write_only",
    # The value to set if it doesn't come from an attribute, None otherwise. The builder never
    # passes None as a fixed value, since None means "use the attribute's default".
    "fixed_value",
])

def make_transition(*, operations, fixed_values, original_settings_label):
    outputs = [_get_settings_key(setting) for setting in operations]

    # Bazel fails to apply a transition that declares an unreadable setting as an input, even if the
    # transition never reads it. Setting a value doesn't require the current one.
    inputs = [_get_settings_key(setting) for setting in operations if not is_write_only(setting)]
    if original_settings_label:
        inputs.append(str(original_settings_label))
        outputs.append(str(original_settings_label))

    # These only depend on the setting, so compute them once here rather than every time Bazel
    # applies the transition.
    setting_infos = [
        _SettingTransitionInfo(
            setting = setting,
            operation = operation,
            key = _get_settings_key(setting),
            attr_name = validate_and_get_attr_name(setting),
            write_only = is_write_only(setting),
            list_typed_write_only = is_list_typed_write_only(setting),
            fixed_value = fixed_values.get(setting),
        )
        for setting, operation in operations.items()
    ]
    implementation = _make_transition_impl(
        setting_infos = setting_infos,
        original_settings_label = original_settings_label,
    )
    return transition(
        implementation = implementation,
        inputs = inputs,
        outputs = outputs,
    )

def _make_transition_impl(*, setting_infos, original_settings_label):
    return lambda settings, attr: _transition_base_impl(
        settings,
        attr,
        setting_infos = setting_infos,
        original_settings_label = original_settings_label,
    )

def _transition_base_impl(settings, attr, *, setting_infos, original_settings_label):
    # internal_only_reset may be missing if this transition is attached to an extended rule rather
    # than a transitioning alias.
    if original_settings_label and getattr(attr, "internal_only_reset", False):
        original_settings = settings[str(original_settings_label)]
        if original_settings:
            # The reset rule is used in the transitive closure of the transitioning rule. Reset the
            # settings to the recorded original values.
            return json.decode(original_settings)
        else:
            # The reset rule is used in the untransitioned (e.g. the top-level) configuration. We do
            # not want to force users to tag the reset rule target as "manual", so we just make the
            # transition a no-op.
            return {}

    new_settings = {}
    for info in setting_infos:
        setting = info.setting
        operation = info.operation
        key = info.key
        attr_value = info.fixed_value if info.fixed_value != None else getattr(attr, info.attr_name)
        if info.write_only:
            # The builder only allows set() for these settings. Bazel rejects None for list-typed
            # options, so set them to [] instead.
            if attr_value == None and info.list_typed_write_only:
                attr_value = []
            new_settings[key] = attr_value
            continue

        current_value = settings[key]

        # Bazel rejects None for list-typed options, so set them to [] instead. Other native options
        # are unset, which is only valid for options that can be unset (e.g. --fdo_profile).
        if attr_value == None and is_list(current_value):
            attr_value = []

        # Avoid false positives when setting to None or more complex values by not using
        # 'not is_label(attr_value)'.
        if is_label(current_value) and is_string(attr_value):
            fail(
                "Cannot transition '{}' from {} to {} because the old value is a label but the new value is a string. Please wrap the new value in Label(...) to ensure that it resolves correctly.".format(
                    setting,
                    current_value,
                    attr_value,
                ),
            )
        elif current_value and is_list(current_value) and is_list(attr_value) and all([is_label(v) for v in current_value]) and any([is_string(v) for v in attr_value]):
            fail(
                "Cannot transition '{}' from {} to {} because the old value is a list of labels but the new value is not a list of labels. Please wrap the new values in Label(...) to ensure that they resolve correctly.".format(
                    setting,
                    current_value,
                    attr_value,
                ),
            )
        if operation == "set":
            # Always idempotent.
            new_settings[key] = attr_value
        elif operation in ("extend", "prepend"):
            if not is_list(current_value) or not is_list(attr_value):
                fail(
                    "Cannot {} '{}' from {} to {} because both values must be lists.".format(
                        operation,
                        setting,
                        current_value,
                        attr_value,
                    ),
                )

            # Keep the transition idempotent when transitioned targets depend on one another.
            if operation == "prepend":
                if current_value[:len(attr_value)] == attr_value:
                    new_settings[key] = current_value
                else:
                    new_settings[key] = attr_value + current_value
            elif current_value[-len(attr_value):] == attr_value:
                new_settings[key] = current_value
            else:
                new_settings[key] = current_value + attr_value
        else:
            fail("Unknown operation: {}".format(operation))

    if original_settings_label:
        original_settings_label_str = str(original_settings_label)
        original_settings = settings[original_settings_label_str]

        if original_settings:
            # If the transitioning rule is used again in the transitive closure, we distinguish
            # between two cases:
            # * The non-original settings do not change (e.g. if a java_21_library directly depends
            #   on another java_21_library). In this case we want the new transition to be a no-op,
            #   preserving the original settings as they are.
            # * The non-original settings do change (e.g. if a java_21_library transitively depends
            #   on another java_21_library with an unrelated transition on java_runtime_version in
            #   the middle). We conservatively choose to fail in this situation as it is unclear how
            #   we should update the original settings.
            real_settings = {k: v for k, v in settings.items() if k != original_settings_label_str}

            # Bazel passes the values of some native options, such as --compilation_mode, as special
            # types that don't compare equal to the strings the transition sets them to.
            if _normalize_settings(real_settings) == _normalize_settings(new_settings):
                new_settings[original_settings_label_str] = original_settings
            else:
                fail(
                    ("Cannot transition {} to {} because the original settings are not empty: {}." +
                     "Using a rule produced with with_cfg in the transitive closure of another " +
                     "such rule with a further transition between them is currently not " +
                     "supported. Please file an issue at https://github.com/fmeum/with_cfg.bzl " +
                     "to explain your use case.").format(
                        real_settings,
                        new_settings,
                        original_settings,
                    ),
                )

        else:
            new_settings[str(original_settings_label)] = _encode_settings(settings)

    return new_settings

def _get_settings_key(setting):
    if is_label(setting):
        return str(setting)
    elif is_string(setting):
        return "//command_line_option:" + setting
    else:
        fail("Expected Label or string, got: {} ({})".format(setting, type(setting)))

# None has to be preserved so that a reset unsets nullable options such as --fdo_profile again
# instead of setting them to a label named "None".
_STARLARK_TYPES = {
    type(t): None
    for t in [True, "", 0, 0.0, [], None]
}

def _encode_settings(settings):
    return json.encode(_normalize_settings(settings))

def _normalize_settings(settings):
    # Certain setting values supplied by Bazel are special StarlarkValue types and thus unsupported
    # by json.encode. We work around this by converting everything that isn't a native Starlark
    # type to a string. This also applies to the elements of list-valued settings such as
    # --platforms, which contain Labels.
    return {
        k: _encode_single_setting(v)
        for k, v in settings.items()
    }

def _encode_single_setting(value):
    if is_list(value):
        return [_encode_scalar(v) for v in value]
    return _encode_scalar(value)

def _encode_scalar(value):
    return value if type(value) in _STARLARK_TYPES else str(value)
