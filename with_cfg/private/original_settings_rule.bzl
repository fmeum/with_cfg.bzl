load(":providers.bzl", "OriginalSettingsInfo")

visibility("private")

# Bazel resets a setting at the boundaries its scope names: never for "universal", at exec
# transitions for "target", and also on targets outside the setting's project for "project". A
# record of the original values is only valid while all settings it holds still carry the values
# the transition gave them, so it has to be reset at the same boundaries. Native options have no
# scope, but the exec transition replaces almost all of them, so they share a record with
# scope = "target". Starlark flags get a separate record with a scope that users can choose.
_NATIVE_SUFFIX = "_native"

SCOPES = ["universal", "target", "project"]

def native_original_settings_name(name):
    return name + _NATIVE_SUFFIX

def native_original_settings_label(label):
    return label.same_package_label(native_original_settings_name(label.name))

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
