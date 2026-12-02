load(":providers.bzl", "OriginalSettingsInfo")

visibility("private")

# Bazel resets a build setting at the boundaries its scope names: never for "universal", at exec
# transitions for "target", and also on targets outside the setting's project for "project".
# Without a scope, it behaves like "universal" unless
# --incompatible_exclude_starlark_flags_from_exec_config is set. A record of the original values
# of settings is only valid while all of them still have the values the transition gave them, so
# each scope gets its own record, which Bazel resets at the same boundaries as the settings in it.
SCOPES = ["universal", "target", "project"]

def original_settings_name(name, scope):
    """Returns the name of the record for settings with the given scope (None if unset)."""
    if scope == None:
        return name
    return name + "_" + scope

def original_settings_label(label, scope):
    """Returns the label of the record for settings with the given scope (None if unset)."""
    if scope == None:
        return label
    return label.same_package_label(original_settings_name(label.name, scope))

def _original_settings_impl(ctx):
    return [
        OriginalSettingsInfo(
            json = ctx.build_setting_value,
        ),
    ]

original_settings = rule(
    implementation = _original_settings_impl,
    build_setting = config.string(flag = False),
    attrs = {
        # Read by Bazel 9 and later. Only an explicitly set value takes effect, so this has no
        # default.
        "scope": attr.string(),
    },
    provides = [OriginalSettingsInfo],
)
