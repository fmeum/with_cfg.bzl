load(
    ":original_settings_rule.bzl",
    "SCOPES",
    "original_settings_name",
    "original_settings_without_scope_default",
    _original_settings = "original_settings",
)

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

    The original values are recorded in one build setting per `scope` of the modified settings.
    Bazel 9 and later reset each of them at the same boundaries as the settings it records, so that
    it doesn't configure targets below them a second time and doesn't reset settings to values that
    no longer apply:
    * `<name>_universal`, `<name>_target` and `<name>_project`: settings with the respective
      `scope`.
    * `<name>`: user-defined build settings that don't set `scope` and whose rule, like those of
      bazel_skylib, has a `scope` attribute that defaults to `"universal"`.
    * `<name>_default`: user-defined build settings that don't set `scope` and whose rule has no
      `scope` attribute or no default for it.

    See `resettable()` on [`with_cfg`](#with_cfg) for how settings are assigned a scope.

    Args:
      name: The name of the target.
    """
    for scope in [None] + SCOPES:
        if scope == None:
            # Leaves scope at its default of "universal".
            kwargs = {}
            record_rule = _original_settings
        elif scope == "default":
            # Leaves scope unset without a default.
            kwargs = {}
            record_rule = original_settings_without_scope_default
        else:
            kwargs = {"scope": scope}
            record_rule = _original_settings
        record_rule(
            name = original_settings_name(name, scope),
            build_setting_default = "",
            visibility = ["//visibility:private"],
            **kwargs
        )
