load("@bazel_skylib//rules:common_settings.bzl", "BuildSettingInfo", "string_flag")
load("@rules_testing//lib:analysis_test.bzl", "analysis_test")
load("@rules_testing//lib:test_suite.bzl", "test_suite")
load("//:with_cfg.bzl", "with_cfg")

# More settings than Bazel allows attributes on a single rule (200).
_NUM_FLAGS = 250

_FLAGS = [Label("//with_cfg/tests:fixed_value_flag_{}".format(i)) for i in range(_NUM_FLAGS)]

_ProbeInfo = provider("Values of the probed flags", fields = ["values"])

def _probe_impl(ctx):
    return [_ProbeInfo(values = [flag[BuildSettingInfo].value for flag in ctx.attr._flags])]

_probe = rule(
    implementation = _probe_impl,
    attrs = {"_flags": attr.label_list(default = _FLAGS)},
    provides = [_ProbeInfo],
)

_PlatformInfo = provider("The target platform", fields = ["platform"])

def _platform_probe_impl(ctx):
    return [_PlatformInfo(platform = ctx.fragments.platform.platform)]

_platform_probe = rule(
    implementation = _platform_probe_impl,
    fragments = ["platform"],
    provides = [_PlatformInfo],
)

def _platform_probe_macro(name, **kwargs):
    _platform_probe(name = name, **kwargs)

# The string element is resolved relative to the package of the target, which requires a label_list
# attribute. Only macros are covered: rule extensions resolve such strings relative to
# with_cfg/private, for plain and select() values alike.
_MIXED_PLATFORMS = [Label("//with_cfg/tests:fixed_value_platform_1"), ":fixed_value_platform_2"]

def _mixed_platforms_builder(kind, value):
    return with_cfg(kind, extra_providers = [_PlatformInfo]).set("platforms", value)

_plain_platforms_macro, _plain_platforms_macro_alias = _mixed_platforms_builder(_platform_probe_macro, _MIXED_PLATFORMS).build()
_selected_platforms_macro, _selected_platforms_macro_alias = _mixed_platforms_builder(
    _platform_probe_macro,
    select({"//conditions:default": _MIXED_PLATFORMS}),
).build()

def _probe_macro(name, **kwargs):
    _probe(name = name, **kwargs)

def _many_plain_values_builder(kind):
    builder = with_cfg(kind, extra_providers = [_ProbeInfo])
    for flag in _FLAGS:
        builder.set(flag, "set")
    return builder

# Covers both the extended rule and the transitioning alias used for macros.
_many_plain_values = _many_plain_values_builder(_probe).build()[0]
_many_plain_values_macro, _many_plain_values_macro_alias = _many_plain_values_builder(_probe_macro).build()
_plain_value = with_cfg(_probe, extra_providers = [_ProbeInfo]).set(_FLAGS[0], "set").build()[0]
_selected_value = with_cfg(_probe, extra_providers = [_ProbeInfo]).set(
    _FLAGS[0],
    select({"//conditions:default": "set"}),
).build()[0]

def _many_plain_values_test(name):
    _many_plain_values(name = name + "_rule")
    _many_plain_values_macro(name = name + "_macro")
    analysis_test(
        name = name,
        target = name + "_rule",
        impl = _many_plain_values_test_impl,
        attrs = {"macro": attr.label(default = name + "_macro")},
    )

def _many_plain_values_test_impl(env, target):
    expected = ["set"] * _NUM_FLAGS
    env.expect.that_collection(target[_ProbeInfo].values).contains_exactly(expected)
    env.expect.that_collection(env.ctx.attr.macro[_ProbeInfo].values).contains_exactly(expected)

def _plain_and_selected_value_test(name):
    _plain_value(name = name + "_plain")
    _selected_value(name = name + "_selected")
    analysis_test(
        name = name,
        target = name + "_plain",
        impl = _plain_and_selected_value_test_impl,
        attrs = {"selected": attr.label(default = name + "_selected")},
    )

def _plain_and_selected_value_test_impl(env, target):
    expected = ["set"] + ["default"] * (_NUM_FLAGS - 1)
    env.expect.that_collection(target[_ProbeInfo].values).contains_exactly(expected).in_order()
    env.expect.that_collection(env.ctx.attr.selected[_ProbeInfo].values).contains_exactly(expected).in_order()

def _mixed_label_list_test(name):
    _plain_platforms_macro(name = name + "_plain_macro")
    _selected_platforms_macro(name = name + "_selected_macro")
    analysis_test(
        name = name,
        target = name + "_plain_macro",
        impl = _mixed_label_list_test_impl,
        attrs = {
            "selected_macro": attr.label(default = name + "_selected_macro"),
        },
    )

def _mixed_label_list_test_impl(env, target):
    expected = _MIXED_PLATFORMS[0]
    env.expect.that_str(str(target[_PlatformInfo].platform)).equals(str(expected))
    env.expect.that_str(str(env.ctx.attr.selected_macro[_PlatformInfo].platform)).equals(str(expected))

def fixed_value_test_suite(name):
    for flag in _FLAGS:
        string_flag(name = flag.name, build_setting_default = "default")
    native.platform(name = "fixed_value_platform_1")
    native.platform(name = "fixed_value_platform_2")
    test_suite(
        name = name,
        tests = [
            _many_plain_values_test,
            _mixed_label_list_test,
            _plain_and_selected_value_test,
        ],
    )
