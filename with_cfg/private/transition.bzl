load(":exec_options.bzl", "EXEC_PRESERVED_NATIVE_OPTIONS")
load(":original_settings_rule.bzl", "SCOPES", _record_label = "original_settings_label")
load(":setting.bzl", "validate_and_get_attr_name")
load(":utils.bzl", "is_label", "is_list", "is_string")

visibility("private")

_NATIVE_PREFIX = "//command_line_option:"

def make_transition(*, operations, original_settings_label, scopes = {}):
    settings_keys = [_get_settings_key(setting) for setting in operations]
    if original_settings_label:
        records = _get_records(settings_keys, original_settings_label, scopes)
    else:
        records = []
    keys = settings_keys + [record.key for record in records]
    implementation = _make_transition_impl(
        operations = operations,
        records = records,
    )
    return transition(
        implementation = implementation,
        inputs = keys,
        outputs = keys,
    )

def _get_records(settings_keys, original_settings_label, scopes):
    scopes_by_key = {}
    for setting, scope in scopes.items():
        key = _get_settings_key(setting)
        if key not in settings_keys:
            fail("resettable() got a scope for {}, which this rule doesn't modify".format(setting))
        if is_string(scope) and scope.startswith("exec:"):
            # Bazel 10 and later: the setting takes the value of another flag in the exec
            # configuration, so it is reset at exec transitions just like with "target".
            scope = "target"
        if scope not in SCOPES:
            fail("resettable() got scope {} for {}, expected one of {} or \"exec:--<flag>\"".format(repr(scope), setting, SCOPES))
        if scope in ("project", "default") and key.startswith(_NATIVE_PREFIX):
            fail("resettable() got scope {} for {}, but native options can only be \"universal\" or \"target\"".format(repr(scope), setting))
        scopes_by_key[key] = scope

    # Settings are recorded separately per scope since Bazel resets them at different boundaries.
    # See original_settings_rule.bzl.
    keys_by_scope = {}
    for key in settings_keys:
        keys_by_scope.setdefault(_get_scope(key, scopes_by_key), []).append(key)
    return [
        struct(
            key = str(_record_label(original_settings_label, scope)),
            settings_keys = keys_by_scope[scope],
        )
        for scope in [None] + SCOPES
        if scope in keys_by_scope
    ]

def _get_scope(key, scopes_by_key):
    if key in scopes_by_key:
        return scopes_by_key[key]
    if key.startswith(_NATIVE_PREFIX):
        if key[len(_NATIVE_PREFIX):] in EXEC_PRESERVED_NATIVE_OPTIONS:
            return "universal"
        return "target"
    return None

def _make_transition_impl(*, operations, records):
    return lambda settings, attr: _transition_base_impl(
        settings,
        attr,
        operations = operations,
        records = records,
    )

def _transition_base_impl(settings, attr, *, operations, records):
    # internal_only_reset may be missing if this transition is attached to an extended rule rather
    # than a transitioning alias.
    if records and getattr(attr, "internal_only_reset", False):
        return _reset(settings, records)

    new_settings = {}
    for setting, operation in operations.items():
        attr_name = validate_and_get_attr_name(setting)
        key = _get_settings_key(setting)
        current_value = settings[key]
        attr_value = getattr(attr, attr_name)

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

    for record in records:
        original_settings = settings[record.key]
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
            real_settings = {k: settings[k] for k in record.settings_keys}
            transitioned_settings = {k: new_settings[k] for k in record.settings_keys}

            # Bazel passes the values of some native options, such as --compilation_mode, as special
            # types that don't compare equal to the strings the transition sets them to.
            if _normalize_settings(real_settings) == _normalize_settings(transitioned_settings):
                new_settings[record.key] = original_settings
            else:
                fail(
                    ("Cannot transition {} to {} because the original settings are not empty: {}." +
                     "Using a rule produced with with_cfg in the transitive closure of another " +
                     "such rule with a further transition between them is currently not " +
                     "supported. Please file an issue at https://github.com/fmeum/with_cfg.bzl " +
                     "to explain your use case.").format(
                        real_settings,
                        transitioned_settings,
                        original_settings,
                    ),
                )
        else:
            new_settings[record.key] = _encode_settings({k: settings[k] for k in record.settings_keys})

    return new_settings

def _reset(settings, records):
    new_settings = {}
    for record in records:
        original_settings = settings[record.key]
        if original_settings:
            new_settings.update(json.decode(original_settings))
            new_settings[record.key] = ""
    if not new_settings:
        # The reset rule is used in the untransitioned (e.g. the top-level) configuration. We do
        # not want to force users to tag the reset rule target as "manual", so we just make the
        # transition a no-op.
        return {}

    # A record that is empty while another one isn't has been reset at a boundary (e.g. an exec
    # transition) that also reset the settings it held, so they keep their current values.
    for record in records:
        if record.key not in new_settings:
            new_settings[record.key] = settings[record.key]
            for key in record.settings_keys:
                new_settings[key] = settings[key]
    return new_settings

def _get_settings_key(setting):
    if is_label(setting):
        return str(setting)
    elif is_string(setting):
        return _NATIVE_PREFIX + setting
    else:
        fail("Expected Label or string, got: {} ({})".format(setting, type(setting)))

_STARLARK_TYPES = {
    type(t): None
    for t in [True, "", 0, 0.0, []]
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
