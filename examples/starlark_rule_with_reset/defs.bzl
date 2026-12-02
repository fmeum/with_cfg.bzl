load("@with_cfg.bzl", "with_cfg")

CompilationModeInfo = provider(
    doc = "The compilation mode a target was configured with.",
    fields = ["mode"],
)

def _compilation_mode_impl(ctx):
    return [CompilationModeInfo(mode = ctx.var["COMPILATION_MODE"])]

compilation_mode = rule(implementation = _compilation_mode_impl)

# A resettable rule built from a Starlark rule uses rule extension, which
# attaches the transition to the rule itself. Bazel may apply it again to the
# configuration it produced.
_builder = with_cfg(compilation_mode, extra_providers = [CompilationModeInfo])
_builder.set("compilation_mode", "dbg")
_builder.resettable(Label(":dbg_compilation_mode_original_settings"))
dbg_compilation_mode, _dbg_compilation_mode_reset = _builder.build()

def _compilation_mode_test_impl(ctx):
    mode = ctx.attr.target[CompilationModeInfo].mode
    if mode != ctx.attr.expected:
        fail("{} has compilation mode {}, expected {}".format(ctx.attr.target.label, mode, ctx.attr.expected))
    return []

compilation_mode_check = rule(
    implementation = _compilation_mode_test_impl,
    doc = "Fails if `target` isn't configured with the `expected` compilation mode.",
    attrs = {
        "expected": attr.string(),
        "target": attr.label(providers = [CompilationModeInfo]),
    },
)
