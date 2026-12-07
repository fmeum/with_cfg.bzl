load("@bazel_features//:features.bzl", "bazel_features")
load(":extend.bzl", "make_transitioned_rule")
load(":frontend.bzl", "get_frontend")
load(":select.bzl", "map_attr")
load(":setting.bzl", "get_attr_type", "is_write_only", "validate_and_get_attr_name")
load(":transition.bzl", "make_transition")
load(":transitioning_alias.bzl", "make_transitioning_alias")
load(":utils.bzl", "is_label", "is_list", "is_select")
load(":wrapper.bzl", "make_wrapper")

visibility("private")

# buildifier: disable=unnamed-macro
def make_builder(rule_info):
    return _make_builder(rule_info)

# buildifier: disable=uninitialized
def _make_builder(rule_info, *, values = {}, operations = {}):
    values = dict(values)
    operations = dict(operations)
    mutable_has_been_built = [False]
    mutable_original_settings_label = []
    attrs_to_reset = []
    overrides_allowed = {k: None for k in values}

    record_setting = lambda operation, setting, value: _record_setting(
        operation,
        setting,
        value,
        self = self,
        values = values,
        operations = operations,
        mutable_has_been_built = mutable_has_been_built,
        overrides_allowed = overrides_allowed,
    )

    self = struct(
        build = lambda: _build(
            rule_info = rule_info,
            values = values,
            operations = operations,
            mutable_has_been_built = mutable_has_been_built,
            mutable_original_settings_label = mutable_original_settings_label,
            attrs_to_reset = attrs_to_reset,
        ),
        extend = lambda setting, value: record_setting("extend", setting, value),
        prepend = lambda setting, value: record_setting("prepend", setting, value),
        set = lambda setting, value: record_setting("set", setting, value),
        resettable = lambda label: _resettable(
            label,
            self = self,
            mutable_original_settings_label = mutable_original_settings_label,
            mutable_has_been_built = mutable_has_been_built,
        ),
        reset_on_attrs = lambda *attrs: _reset_on_attrs(
            attrs,
            self = self,
            attrs_to_reset = attrs_to_reset,
            mutable_has_been_built = mutable_has_been_built,
        ),
        clone = lambda: _clone(
            rule_info = rule_info,
            values = values,
            operations = operations,
        ),
    )
    return self

def _build(*, rule_info, values, operations, mutable_has_been_built, mutable_original_settings_label, attrs_to_reset):
    if mutable_has_been_built[0]:
        fail("build() can only be called once")
    mutable_has_been_built[0] = True

    if mutable_original_settings_label:
        original_settings_label = mutable_original_settings_label[0]
    else:
        original_settings_label = None

    if attrs_to_reset and not original_settings_label:
        fail("reset_on_attrs() can only be used together with resettable()")

    write_only_settings = [setting for setting in operations if is_write_only(setting)]
    if original_settings_label and write_only_settings:
        fail("resettable() can't be used together with {} because Bazel doesn't let transitions read their original values".format(
            ", ".join(["'{}'".format(setting) for setting in write_only_settings]),
        ))

    # Bazel limits rules to 200 attributes, so values that don't need to be resolved by a rule
    # attribute are passed to the transition directly.
    fixed_values = {
        setting: value
        for setting, value in values.items()
        if _is_fixed_value(value)
    }
    values = {
        setting: value
        for setting, value in values.items()
        if setting not in fixed_values
    }

    transition = make_transition(
        operations = operations,
        fixed_values = fixed_values,
        original_settings_label = original_settings_label,
    )

    # Resetting attributes is not yet supported with the extended rule approach.
    if bazel_features.rules.rule_extension_apis_available and rule_info.supports_extension and not attrs_to_reset:
        transitioned_rule = make_transitioned_rule(
            rule_info = rule_info,
            transition = transition,
            values = values,
        )
        if original_settings_label:
            transitioning_alias = make_transitioning_alias(
                providers = rule_info.providers,
                transition = transition,
                values = values,
                original_settings_label = original_settings_label,
            )
            return transitioned_rule, transitioning_alias
        return transitioned_rule, None

    transitioning_alias = make_transitioning_alias(
        providers = rule_info.providers,
        transition = transition,
        values = values,
        original_settings_label = original_settings_label,
    )
    frontend = get_frontend(
        executable = rule_info.executable,
        test = rule_info.test,
    )
    wrapper = make_wrapper(
        rule_info = rule_info,
        frontend = frontend,
        transitioning_alias = transitioning_alias,
        values = values,
        original_settings_label = original_settings_label,
        attrs_to_reset = attrs_to_reset,
    )

    return wrapper, transitioning_alias

def _is_fixed_value(value):
    # select() is only resolved by an attribute. None means "use the attribute's default", which
    # the transition would otherwise see as a literal None. Label-typed attributes resolve string
    # elements (e.g. [Label("//:p1"), ":p2"]) relative to the package of the target.
    # get_attr_type also rejects unsupported types at load time.
    return not is_select(value) and value != None and get_attr_type(value) not in ("label", "label_list")

def _record_setting(operation, setting, value, *, self, values, operations, mutable_has_been_built, overrides_allowed):
    if mutable_has_been_built[0]:
        fail("{}() can only be called before build()".format(operation))
    validate_and_get_attr_name(setting)
    if operation != "set" and is_write_only(setting):
        fail("Cannot {} setting '{}' because Bazel doesn't let transitions read its current value, use set() instead".format(operation, setting))
    if setting in values:
        if setting in overrides_allowed:
            overrides_allowed.pop(setting)
        else:
            fail("Cannot {} setting '{}' because it has already been added to this builder (consider using clone())".format(operation, setting))

    # Make a deep copy so that subsequent modification doesn't affect the builder state.
    # This improves readability but is also necessary for clone() to work correctly.
    values[setting] = map_attr(_clone_value_deeply, value)
    operations[setting] = operation
    return self

def _resettable(label, *, self, mutable_original_settings_label, mutable_has_been_built):
    if mutable_has_been_built[0]:
        fail("resettable() can only be called before build()")
    if mutable_original_settings_label:
        fail("resettable() can only be called once")
    if not is_label(label):
        fail("resettable() must be called with a Label(...) of an 'original_settings` target")
    mutable_original_settings_label.append(label)
    return self

def _reset_on_attrs(attrs, *, self, attrs_to_reset, mutable_has_been_built):
    if mutable_has_been_built[0]:
        fail("reset_on_attrs() can only be called before build()")
    if not attrs:
        fail("reset_on_attrs() must be called with at least one attribute name")
    if attrs_to_reset:
        fail("reset_on_attrs() can only be called once")
    attrs_to_reset.extend(attrs)
    return self

def _clone(*, rule_info, values, operations):
    return _make_builder(rule_info, values = values, operations = operations)

def _clone_value_deeply(value):
    # We only support valid types for settings values.
    if is_list(value):
        return list(value)

    # All other valid types are immutable.
    return value
