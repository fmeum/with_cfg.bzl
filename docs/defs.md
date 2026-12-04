<!-- Generated with Stardoc: http://skydoc.bazel.build -->



<a id="original_settings"></a>

## original_settings

<pre>
load("@with_cfg.bzl", "original_settings")

original_settings(*, <a href="#original_settings-name">name</a>)
</pre>

Stores the original settings modified by a "resettable" rule constructed with `with_cfg`.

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


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="original_settings-name"></a>name |  The name of the target.   |  none |


<a id="with_cfg"></a>

## with_cfg

<pre>
load("@with_cfg.bzl", "with_cfg")

with_cfg(<a href="#with_cfg-kind">kind</a>, *, <a href="#with_cfg-executable">executable</a>, <a href="#with_cfg-implicit_targets">implicit_targets</a>, <a href="#with_cfg-extra_providers">extra_providers</a>)
</pre>

Creates a new rule out of an existing one with modified Bazel flags or build settings.

Example:
```python
load("@with_cfg.bzl", "with_cfg")

my_foo_binary, _my_foo_binary_internal = with_cfg(
    foo_binary
).set(
    "platforms",
    [Label("//platforms:my_platform")],
).extend(
    Label("//config:foo_opts"),
    ["--bar", "--baz"],
).build()
```


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="with_cfg-kind"></a>kind |  The rule (or macro) to use as a base.   |  none |
| <a id="with_cfg-executable"></a>executable |  Whether the base rule is executable.<br><br>Defaults to `True` if the name of the base rule name ends with `_binary`.   |  `None` |
| <a id="with_cfg-implicit_targets"></a>implicit_targets |  A list of patterns of implicit targets provided by the base rule.<br><br>A pattern is evaluated with `format` and supplied the following variables: <ul>   <li>`{name}`: The full name of the target (e.g. `subdir/my_target`).   <li>`{basename}`: The basename of the target (e.g. `my_target`).   <li>`{dirprefix}`: The directory prefix of the target (e.g. `subdir/`, usually empty). </ul> Not required for rules shipped with Bazel (`cc_*`, `java_*`).   |  `None` |
| <a id="with_cfg-extra_providers"></a>extra_providers |  Additional providers to forward from the base rule or macro.   |  `[]` |

**RETURNS**

A builder with the following methods:

* `set(setting, value)`: If `setting` is a string (e.g. `java_runtime_version`), then the
  corresponding native Bazel flag (e.g. `--java_runtime_version`) is set to `value`. If
  `setting` is a [`Label`](https://bazel.build/rules/lib/builtins/Label) of a [user-defined
  build setting](https://bazel.build/extending/config#user-defined-build-settings), then that
  setting is set to `value`. `value` can be a `select` expression.
* `extend(setting, value)`: Like `set`, but instead of setting the setting to `value`, the
  entries of `value` are appended to the current value if it doesn't already have them as a
  suffix. `value` has to be a list or a `select` expression evaluating to a list. This is
  useful for repeatable settings such as `copt`.
* `prepend(setting, value)`: Like `extend`, but inserts the entries of `value` before the
  current value unless they already form its prefix. An empty list preserves the current value.
* `resettable(original_settings_label, *, scopes = {})`: If called on the builder, the
  resulting rule will store the original values of the settings it modifies in the
  [`original_settings`](#original_settings) target referenced by the `Label`
  `original_settings_label`. This allows users to reset the settings to their original values
  for certain dependencies by wrapping them in the reset rule returned by the `build()` method
  (see below). The [`original_settings`](#original_settings) target should be declared in the
  package containing the `.bzl` file with the `with_cfg` call.

  The original values are recorded per `scope` of the settings, so that Bazel 9 and later
  reset each record at the same boundaries as the settings in it. `scopes` maps settings
  modified by the rule to their `scope` and has to contain every user-defined build setting
  that sets one (`"universal"`, `"target"`, `"project"` or `"exec:--<flag>"`). It also has
  to map user-defined build settings that don't set a `scope` to `"default"` if their rule
  has no `scope` attribute or no default for it. All other user-defined build settings are
  assumed to come from a rule that, like those of bazel_skylib, has a `scope` attribute that
  defaults to `"universal"` and to leave it unset. A `"project"`-scoped setting has to belong
  to the same project as the [`original_settings`](#original_settings) target. Native
  options don't need to be listed: the ones that the exec transition keeps (such as
  `extra_toolchains`) are treated as `"universal"`, all others (such as `platforms` or
  `copt`) as `"target"`. List one only to override this, for example if a different Bazel
  version's exec transition treats it differently.

  Using `resettable` requires the Bazel flag `--experimental_output_directory_naming_scheme`
  to be set to `diff_against_dynamic_baseline`, which is the default as of Bazel 7.
* `reset_on_attrs(*attrs)`: If called with one or more attribute names, the settings modified
  via `set()` and `extend()` are automatically reset to their original values for all
  dependencies listed in any of these attributes. This requires `resettable()` to be called on
  the builder and is equivalent to manually wrapping each dependency with the reset rule.
* `build()`: Returns a pair of:

  * a macro that behaves like the original rule, except that the targets created from it *and
    all their transitive dependencies* have the Bazel flags and user-defined build settings
    supplied to `set` and `extend` set to the given values.
  * a rule that depends on whether `resettable()` has been called on the builder:

    * If `resettable()` has not been called, this rule is only used internally by the macro,
      but has to be assigned to a global variable in a `.bzl` file to comply with Bazel
      restrictions. It is recommended to chose a name starting with `_` as the rule should not
      be exported or used directly. While the exact name does not matter, it does show up in
      `query --output=build` output, can match `query`'s `kind` operator, and must not end
      with `_test`.
    * If `resettable()` has been called, this rule is the reset rule that can be used to
      return the settings modified by the macro to their original values for specific
      dependencies. The reset rule has a single attribute, `exports`, which accepts a single
      label. The rule will forward all builtin providers as well as the ones specified in
      `extra_providers` from the "exported" target after resetting the settings for it.

  build() can only be called once on a builder. Subsequent calls to other methods except
  `clone()` will fail.
* `clone()`: Returns a new builder with the same rule and settings as the original one, but
  acts as if `resettable()` and `reset_on_attrs()` have not been called. `set` and `extend`
  can be called on this builder even for settings that had already been added to the original
  builder. This is useful to create multiple rules with slightly different settings.


