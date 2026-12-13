load("@with_cfg.bzl", "with_cfg")

ObservedOptionsInfo = provider(
    doc = "The values of some native options that a target was configured with.",
    fields = ["options"],
)

_OBSERVED_OPTIONS = ["copt", "fdo_profile", "host_copt"]

def _observed_options_impl(ctx):
    return [ObservedOptionsInfo(options = json.decode(ctx.build_setting_value))]

observed_options = rule(
    implementation = _observed_options_impl,
    build_setting = config.string(),
)

_OBSERVED_OPTIONS_SETTING = str(Label(":observed_options"))

def _encode_option(value):
    return str(value) if type(value) == "Label" else value

def _observe_transition_impl(settings, _attr):
    return {
        _OBSERVED_OPTIONS_SETTING: json.encode({
            option: _encode_option(settings["//command_line_option:" + option])
            for option in _OBSERVED_OPTIONS
        }),
    }

_observe_transition = transition(
    implementation = _observe_transition_impl,
    inputs = ["//command_line_option:" + option for option in _OBSERVED_OPTIONS],
    outputs = [_OBSERVED_OPTIONS_SETTING],
)

def _observer_impl(ctx):
    return [ctx.attr._observed_options[ObservedOptionsInfo]]

observer = rule(
    implementation = _observer_impl,
    doc = "Records the values of the observed options in the configuration it is used in.",
    cfg = _observe_transition,
    attrs = {
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
        "_observed_options": attr.label(default = ":observed_options"),
    },
)

def _forward_impl(ctx):
    return [ctx.attr.dep[ObservedOptionsInfo]]

_forward = rule(
    implementation = _forward_impl,
    attrs = {"dep": attr.label(providers = [ObservedOptionsInfo])},
)

def _forward_macro(name, **kwargs):
    _forward(name = name, **kwargs)

# Like an application that is built with a profile.
_app_builder = with_cfg(_forward, extra_providers = [ObservedOptionsInfo])
_app_builder.set("fdo_profile", Label(":profile"))
_app_builder.set("host_copt", ["-O3"])
_app_builder.set("copt", ["-g"])
app, _app = _app_builder.build()

# Like a runtime library that must not be built with the application's profile.
# None unsets the nullable fdo_profile, sets the list-valued host_copt to [] and
# leaves copt as it is.
_unset_builder = with_cfg(_forward, extra_providers = [ObservedOptionsInfo])
_unset_builder.set("fdo_profile", None)
_unset_builder.set("host_copt", None)
_unset_builder.extend("copt", None)
unset, _unset = _unset_builder.build()

# A legacy macro always uses the wrapper rather than rule extension.
_unset_macro_builder = with_cfg(_forward_macro, extra_providers = [ObservedOptionsInfo])
_unset_macro_builder.set("fdo_profile", None)
_unset_macro_builder.set("host_copt", None)
_unset_macro_builder.extend("copt", None)
unset_macro, _unset_macro = _unset_macro_builder.build()

# Resetting has to restore an fdo_profile that was originally unset.
_resettable_builder = with_cfg(_forward, extra_providers = [ObservedOptionsInfo])
_resettable_builder.set("fdo_profile", Label(":profile"))
_resettable_builder.resettable(Label(":original_settings"))
resettable, resettable_reset = _resettable_builder.build()

def _options_check_impl(ctx):
    actual = ctx.attr.target[ObservedOptionsInfo].options
    expected = json.decode(ctx.attr.expected)
    for option, value in expected.items():
        if actual[option] != value:
            fail("{} has {} = {}, expected {}".format(ctx.attr.target.label, option, repr(actual[option]), repr(value)))
    return []

_options_check = rule(
    implementation = _options_check_impl,
    attrs = {
        "expected": attr.string(),
        "target": attr.label(providers = [ObservedOptionsInfo]),
    },
)

def options_check(*, name, target, expected):
    """Fails if `target` isn't configured with the `expected` values of the observed options.

    Args:
      name: The name of the target.
      target: A target that forwards `ObservedOptionsInfo` from an `observer`.
      expected: A dict from option names to their expected values. The value of `fdo_profile` is
        either `None` or a label string relative to the current package.
    """
    if expected.get("fdo_profile"):
        expected = expected | {"fdo_profile": str(native.package_relative_label(expected["fdo_profile"]))}
    _options_check(
        name = name,
        target = target,
        expected = json.encode(expected),
    )
