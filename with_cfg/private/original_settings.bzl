load(":original_settings_rule.bzl", "SCOPES", "original_settings_name", _original_settings = "original_settings")

visibility("//with_cfg")

def original_settings(*, name):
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

    The original values are recorded in one build setting per `scope` of the modified settings:
    `<name>` for user-defined build settings without a `scope`, and `<name>_universal`,
    `<name>_target` and `<name>_project` with the respective `scope`. With Bazel 9 and later, each
    of them is reset at the same boundaries as the settings it records, so that it doesn't
    configure targets below them a second time and doesn't reset settings to values that no longer
    apply. See `resettable()` on [`with_cfg`](#with_cfg) for how settings are assigned a scope.

    Args:
      name: The name of the target.
    """
    for scope in [None] + SCOPES:
        scope_kwargs = {"scope": scope} if scope != None else {}
        _original_settings(
            name = original_settings_name(name, scope),
            build_setting_default = "",
            visibility = ["//visibility:private"],
            **scope_kwargs
        )
