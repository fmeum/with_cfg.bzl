load("@bazel_features//:features.bzl", "bazel_features")
load("@with_cfg.bzl", "with_cfg")

def _executable_test_impl(ctx):
    executable = ctx.actions.declare_file(ctx.label.name)
    ctx.actions.symlink(output = executable, target_file = ctx.executable.binary)
    return [DefaultInfo(
        executable = executable,
        runfiles = ctx.attr.binary[DefaultInfo].default_runfiles,
    )]

executable_test = rule(
    implementation = _executable_test_impl,
    attrs = {
        "binary": attr.label(
            cfg = "target",
            executable = True,
            mandatory = True,
        ),
    },
    test = True,
)

# Starlark transitions can't read --test_timeout, but they can still set it.
_short_timeout_test, _short_timeout_test_internal = with_cfg(executable_test).set("test_timeout", "17").build()

def short_timeout_test(**kwargs):
    # Test settings only reach the test action if the test target itself is transitioned, which
    # requires rule extension.
    if bazel_features.rules.rule_extension_apis_available:
        _short_timeout_test(**kwargs)
