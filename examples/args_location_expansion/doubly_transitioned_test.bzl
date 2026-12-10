load("@bazel_features//:features.bzl", "bazel_features")
load("@with_cfg.bzl", "frontend_test", "with_cfg")
load("//args_location_expansion/rules:defs.bzl", "transitioned_test")

# Test environment is part of TestRunner's configuration.
def _set_test_env(settings, _attr):
    test_env = settings["//command_line_option:test_env"]
    return {"//command_line_option:test_env": test_env + ["WITH_CFG_TEST_FRONTEND=outer"]}

_test_env = transition(
    implementation = _set_test_env,
    inputs = ["//command_line_option:test_env"],
    outputs = ["//command_line_option:test_env"],
)

has_test_frontend = bazel_features.rules.rule_extension_apis_available

_outer_test = rule(
    implementation = lambda ctx: ctx.super(),
    parent = frontend_test,
    cfg = _test_env,
) if has_test_frontend else None

_builder = with_cfg(transitioned_test, test_frontend = _outer_test)
_builder.set(Label("//args_location_expansion/rules:with_cfg_setting"), "with_cfg")
doubly_transitioned_test, _doubly_transitioned_test_ = _builder.build()
