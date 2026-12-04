load(":providers.bzl", "OriginalSettingsInfo")

visibility("private")

# Bazel resets a build setting at the boundaries its scope names: never for "universal", at exec
# transitions for "target", and also on targets outside the setting's project for "project". A
# build setting without a scope behaves like "universal" unless
# --incompatible_exclude_starlark_flags_from_exec_config is set (the default as of Bazel 10), in
# which case it behaves like "target". Bazel 9 only takes an explicitly set scope attribute into
# account, while Bazel 10 also uses the attribute's default.
#
# A record of the original values of settings is only valid while all of them still have the values
# the transition gave them, so each scope gets its own record, which Bazel resets at the same
# boundaries as the settings in it:
# * None: settings of rules that, like bazel_skylib's, have a scope attribute that defaults to
#   "universal" and isn't set.
# * "universal", "target", "project": settings with that scope.
# * "default": settings of rules whose scope attribute has no default (or that have none) and isn't
#   set.
SCOPES = ["universal", "target", "project", "default"]

def original_settings_name(name, scope):
    """Returns the name of the record for settings with the given scope (see SCOPES)."""
    if scope == None:
        return name
    return name + "_" + scope

def original_settings_label(label, scope):
    """Returns the label of the record for settings with the given scope (see SCOPES)."""
    if scope == None:
        return label
    return label.same_package_label(original_settings_name(label.name, scope))

def _original_settings_impl(ctx):
    return [
        OriginalSettingsInfo(
            json = ctx.build_setting_value,
        ),
    ]

def _make_original_settings_rule(scope_attr):
    return rule(
        implementation = _original_settings_impl,
        build_setting = config.string(flag = False),
        attrs = {
            "scope": scope_attr,
        },
        provides = [OriginalSettingsInfo],
    )

# Used for all records except the one for "default", which leaves scope unset.
original_settings = _make_original_settings_rule(attr.string(default = "universal"))

original_settings_without_scope_default = _make_original_settings_rule(attr.string())
