load("@with_cfg.bzl", "with_cfg")

def _project_flag_impl(_ctx):
    return []

# A bool flag with a scope attribute, as bazel_skylib's flags have.
project_flag = rule(
    implementation = _project_flag_impl,
    build_setting = config.bool(flag = True),
    attrs = {"scope": attr.string(default = "target")},
)

def _empty_file_impl(ctx):
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    ctx.actions.write(out, "")
    return [DefaultInfo(files = depset([out]))]

empty_file = rule(implementation = _empty_file_impl)

_builder = with_cfg(native.filegroup)
_builder.set(Label(":flag"), True)
_builder.resettable(Label(":project_filegroup_original_settings"))
project_filegroup, project_filegroup_reset = _builder.build()

def _root(files, short_path):
    for f in files.to_list():
        if f.short_path == short_path:
            return f.root.path
    fail("{} not found".format(short_path))

def _same_configuration_test_impl(ctx):
    transitioned = ctx.attr.transitioned[DefaultInfo].files
    errors = []
    for target in ctx.attr.same:
        f = target[DefaultInfo].files.to_list()[0]
        if _root(transitioned, f.short_path) != f.root.path:
            errors.append("{} was configured again under the transition".format(target.label))
    for target in ctx.attr.different:
        f = target[DefaultInfo].files.to_list()[0]
        if _root(transitioned, f.short_path) == f.root.path:
            errors.append("{} was not transitioned".format(target.label))
    script = ctx.actions.declare_file(ctx.label.name + ".sh")
    ctx.actions.write(
        script,
        "\n".join(["#!/usr/bin/env bash"] + ["echo 'ERROR: {}'".format(e) for e in errors] + ["exit {}".format(1 if errors else 0), ""]),
        is_executable = True,
    )
    return [DefaultInfo(executable = script)]

# Checks, at analysis time, which of the targets under `transitioned` share
# their configuration with the untransitioned targets of the same name.
same_configuration_test = rule(
    implementation = _same_configuration_test_impl,
    attrs = {
        "different": attr.label_list(),
        "same": attr.label_list(),
        "transitioned": attr.label(),
    },
    test = True,
)
