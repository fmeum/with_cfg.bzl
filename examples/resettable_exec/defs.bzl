load("@bazel_features//:features.bzl", "bazel_features")
load("@with_cfg.bzl", "with_cfg")

# Only Bazel 9 and later reset build settings according to their scope. Before,
# the records of the original values of native options remain in the exec
# configuration and project-scoped settings apply everywhere. bazel_features
# has no entry for scopes, so this keys off one that was added in the 9.0
# prereleases.
NEEDS_SCOPES = [] if bazel_features.rules.no_struct_field_denylist else ["@platforms//:incompatible"]

def _tool_impl(ctx):
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(out, "")
    return [DefaultInfo(files = depset([out]))]

# Stands in for a tool built in the exec configuration.
tool = rule(implementation = _tool_impl)

def _uses_tools_impl(ctx):
    return [DefaultInfo(files = depset(transitive = [t[DefaultInfo].files for t in ctx.attr.tools]))]

# Returns the files of its exec dependencies so that their configuration can be checked.
uses_tools = rule(
    implementation = _uses_tools_impl,
    attrs = {"tools": attr.label_list(cfg = "exec")},
)

_native = with_cfg(uses_tools)
_native.set("copt", ["-DWITH_CFG"])
_native.resettable(Label(":native_original_settings"))
native_uses_tools, _native_uses_tools_reset = _native.build()

_native_reset_tools = with_cfg(uses_tools)
_native_reset_tools.set("copt", ["-DWITH_CFG"])
_native_reset_tools.resettable(Label(":native_reset_tools_original_settings"))
_native_reset_tools.reset_on_attrs("tools")
native_reset_tools_uses_tools, _native_reset_tools_uses_tools_reset = _native_reset_tools.build()

_starlark_reset_tools = with_cfg(uses_tools)
_starlark_reset_tools.set(Label(":flag"), "transitioned")
_starlark_reset_tools.resettable(Label(":starlark_reset_tools_original_settings"))
_starlark_reset_tools.reset_on_attrs("tools")
starlark_reset_tools_uses_tools, _starlark_reset_tools_uses_tools_reset = _starlark_reset_tools.build()

_mixed_reset_tools = with_cfg(uses_tools)
_mixed_reset_tools.set("copt", ["-DWITH_CFG"])
_mixed_reset_tools.set(Label(":flag"), "transitioned")
_mixed_reset_tools.resettable(Label(":mixed_reset_tools_original_settings"))
_mixed_reset_tools.reset_on_attrs("tools")
mixed_reset_tools_uses_tools, _mixed_reset_tools_uses_tools_reset = _mixed_reset_tools.build()

_toolchains_reset_tools = with_cfg(uses_tools)
_toolchains_reset_tools.set("extra_toolchains", [str(Label(":unused_toolchain"))])
_toolchains_reset_tools.resettable(Label(":toolchains_reset_tools_original_settings"))
_toolchains_reset_tools.reset_on_attrs("tools")
toolchains_reset_tools_uses_tools, _toolchains_reset_tools_uses_tools_reset = _toolchains_reset_tools.build()

def _unscoped_string_flag_impl(_ctx):
    return []

# Unlike bazel_skylib's flags, this has no scope attribute, so it is excluded
# from the exec configuration with Bazel 10 and later.
unscoped_string_flag = rule(
    implementation = _unscoped_string_flag_impl,
    build_setting = config.string(flag = True),
)

_default_flag_reset_tools = with_cfg(uses_tools)
_default_flag_reset_tools.set(Label(":default_flag"), "transitioned")
_default_flag_reset_tools.resettable(
    Label(":default_flag_reset_tools_original_settings"),
    scopes = {Label(":default_flag"): "default"},
)
_default_flag_reset_tools.reset_on_attrs("tools")
default_flag_reset_tools_uses_tools, _default_flag_reset_tools_uses_tools_reset = _default_flag_reset_tools.build()

def _unused_toolchain_impl(_ctx):
    return [platform_common.ToolchainInfo()]

unused_toolchain = rule(implementation = _unused_toolchain_impl)

_target_flag = with_cfg(uses_tools)
_target_flag.set(Label(":target_flag"), "transitioned")
_target_flag.resettable(
    Label(":target_flag_original_settings"),
    scopes = {Label(":target_flag"): "target"},
)
target_flag_uses_tools, _target_flag_uses_tools_reset = _target_flag.build()

def _same_exec_configuration_impl(ctx):
    expected_roots = {f.short_path: f.root.path for f in ctx.files.expected}
    for target in ctx.attr.targets:
        found = False
        for f in target[DefaultInfo].files.to_list():
            if f.short_path not in expected_roots:
                continue
            found = True
            if f.root.path != expected_roots[f.short_path]:
                fail("{} is built in {} below {}, but in {} in the regular exec configuration".format(
                    f.short_path,
                    f.root.path,
                    target.label,
                    expected_roots[f.short_path],
                ))
        if not found:
            fail("{} doesn't provide any of {}".format(target.label, expected_roots.keys()))
    return []

same_exec_configuration = rule(
    implementation = _same_exec_configuration_impl,
    doc = "Fails if the files of `expected` are built in a different configuration below `targets` than in the regular exec configuration.",
    attrs = {
        "expected": attr.label(cfg = "exec"),
        "targets": attr.label_list(),
    },
)

def _roots(target):
    return {f.short_path: f.root.path for f in target[DefaultInfo].files.to_list()}

def _same_configuration_impl(ctx):
    a_roots = _roots(ctx.attr.a)
    b_roots = _roots(ctx.attr.b)
    for targets, expect_same in [(ctx.attr.same, True), (ctx.attr.different, False)]:
        for target in targets:
            for f in target[DefaultInfo].files.to_list():
                if f.short_path not in a_roots or f.short_path not in b_roots:
                    fail("{} isn't provided by both {} and {}".format(f.short_path, ctx.attr.a.label, ctx.attr.b.label))
                if (a_roots[f.short_path] == b_roots[f.short_path]) != expect_same:
                    fail("{} is built in {} below {} and in {} below {}, expected {} configurations".format(
                        f.short_path,
                        a_roots[f.short_path],
                        ctx.attr.a.label,
                        b_roots[f.short_path],
                        ctx.attr.b.label,
                        "the same" if expect_same else "different",
                    ))
    return []

same_configuration = rule(
    implementation = _same_configuration_impl,
    doc = "Fails unless the files of `same` are built in the same configuration below `a` and `b` and those of `different` aren't.",
    attrs = {
        "a": attr.label(),
        "b": attr.label(),
        "different": attr.label_list(),
        "same": attr.label_list(),
    },
)

# Gives :default_flag a value other than its default, so that the value it is
# reset to below an exec transition differs from the one the exec transition
# gives it with Bazel 10 and later.
_outer = with_cfg(same_exec_configuration)
_outer.set(Label(":default_flag"), "outer")
outer_same_exec_configuration, _outer_same_exec_configuration_internal = _outer.build()
