load("@with_cfg.bzl", "with_cfg")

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
