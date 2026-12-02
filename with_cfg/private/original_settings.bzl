load(":original_settings_rule.bzl", "SCOPES", "native_original_settings_name", _original_settings = "original_settings")

visibility("//with_cfg")

def original_settings(*, name, scope = None):
    """Stores the original settings modified by a "resettable" rule constructed with `with_cfg`.

    Targets of this rule are only created for [`with_cfg`](#with_cfg)'s `resettable()` method. A
    single target of this rule should be created for each resettable rule created with `with_cfg`,
    in the BUILD file where the resettable rule is defined.

    `visibility` does not need to be set.

    Example:
    ```python
    # pkg/defs.bzl
    load("@with_cfg.bzl", "with_cfg")
    my_foo_binary, _my_foo_binary_internal = with_cfg(
        foo_binary
    ).set(
        "platforms",
        [Label("//platforms:my_platform")],
    ).resettable(
        Label(":my_foo_binary_original_settings"),
    ).build()

    # pkg/BUILD.bazel
    load("@with_cfg.bzl", "original_settings")

    original_settings(
        name = "my_foo_binary_original_settings",
    )
    ```

    The original values are kept in two build settings: `<name>` for user-defined build settings
    and `<name>_native` for native Bazel options. With Bazel 9 and later, each of them is reset at
    the same boundaries as the settings it records, so that it doesn't configure targets below them
    a second time and doesn't reset settings to values that no longer apply. The one for native
    options has `scope = "target"` since the exec transition replaces almost all of them.

    Args:
      name: The name of the target.
      scope: The `scope` of the build setting that records the original values of user-defined
        build settings, as on bazel_skylib's build settings. Set this if all user-defined build
        settings modified by the resettable rule have the same explicit `scope`, for example
        `"project"` if they are project-scoped under the same `PROJECT.scl` file as this target.
        Leave it unset if they don't specify a `scope`. Only has an effect with Bazel 9 and later.
    """
    if scope != None and scope not in SCOPES:
        fail("scope must be one of {}, got: {}".format(SCOPES, repr(scope)))
    starlark_kwargs = {"scope": scope} if scope != None else {}
    _original_settings(
        name = name,
        build_setting_default = "",
        visibility = ["//visibility:private"],
        **starlark_kwargs
    )
    _original_settings(
        name = native_original_settings_name(name),
        build_setting_default = "",
        scope = "target",
        visibility = ["//visibility:private"],
    )
