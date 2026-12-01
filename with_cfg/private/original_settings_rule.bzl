load(":providers.bzl", "OriginalSettingsInfo")

visibility("private")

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
        # Same attribute as bazel_skylib's build settings declare. Bazel reads it to decide where
        # the setting propagates.
        "scope": attr.string(default = "target"),
    },
    provides = [OriginalSettingsInfo],
)
