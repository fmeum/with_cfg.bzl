load("@with_cfg.bzl", "with_cfg")
load("//resettable_exec:defs.bzl", "uses_tools")

_SCOPES = {
    Label(":project_flag"): "project",
    Label("//resettable_exec:target_flag"): "target",
}

# Both share :shared_original_settings, so their records of the target-scoped
# setting are identical.
_project_and_target = with_cfg(native.filegroup)
_project_and_target.set(Label(":project_flag"), "transitioned")
_project_and_target.set(Label("//resettable_exec:target_flag"), "transitioned")
_project_and_target.resettable(Label(":shared_original_settings"), scopes = _SCOPES)
project_and_target_filegroup, _project_and_target_filegroup_reset = _project_and_target.build()

_target = with_cfg(native.filegroup)
_target.set(Label("//resettable_exec:target_flag"), "transitioned")
_target.resettable(
    Label(":shared_original_settings"),
    scopes = {Label("//resettable_exec:target_flag"): "target"},
)
target_filegroup, _target_filegroup_reset = _target.build()

# Modifies settings of every kind: native options that the exec transition
# replaces and keeps, and user-defined build settings without a scope and with
# scope = "target" and "project".
_mixed = with_cfg(uses_tools)
_mixed.set("copt", ["-DWITH_CFG"])
_mixed.set("extra_toolchains", [str(Label("//resettable_exec:unused_toolchain"))])
_mixed.set(Label("//resettable_exec:flag"), "transitioned")
_mixed.set(Label("//resettable_exec:target_flag"), "transitioned")
_mixed.set(Label(":project_flag"), "transitioned")
_mixed.resettable(Label(":mixed_original_settings"), scopes = _SCOPES)
_mixed.reset_on_attrs("tools")
mixed_uses_tools, _mixed_uses_tools_reset = _mixed.build()
