load("@hash63.bzl", "hash63")
load(":select.bzl", "decompose_select_elements")
load(":utils.bzl", "is_bool", "is_int", "is_label", "is_list", "is_select", "is_string")

visibility(["//with_cfg/private/...", "//with_cfg/tests/..."])

def _sanitize_identifier(name):
    """Replaces all characters that can't appear in an identifier with underscores.

    Args:
      name: the string to sanitize

    Returns:
      The sanitized string, which is a valid identifier unless it is empty or starts with a digit
    """
    identifier = ""
    for c in name.elems():
        if c.isalnum():
            identifier += c
        else:
            identifier += "_"
    return identifier

def validate_and_get_attr_name(setting):
    if is_label(setting):
        # Trigger an early error if the label refers to an invalid repo name.
        # buildifier: disable=no-effect
        setting.repo_name

        # The hash only consists of digits, so only the name needs to be sanitized. The prefix
        # ensures that the attribute name starts with a letter as it needs to be a valid identifier.
        return "s_{}_{}".format(hash63(str(setting)), _sanitize_identifier(setting.name))
    elif is_string(setting):
        if setting.startswith("//command_line_option:"):
            fail("Invalid setting \"{}\", did you mean \"{}\"?".format(setting, setting[len("//command_line_option:"):]))

        # Strip leading dashes for "did you mean" suggestions as users may have copy-pasted actual
        # command line flags.
        stripped_setting = setting.lstrip("-")
        if not stripped_setting:
            fail("\"{}\" is not a valid setting".format(stripped_setting))
        if stripped_setting[0] in "@/:":
            fail("Custom build settings can only be referenced via Labels, did you mean Label({})?".format(repr(stripped_setting)))
        if setting.startswith("-"):
            fail("\"{}\" is not a valid setting, did you mean \"{}\"?".format(setting, stripped_setting))

        # Avoid collisions with existing attributes in two cases:
        # 1. The setting is `features`, which is also an attribute common to all rules.
        # 2. Rule extensions are used and the extended rule has an attribute with the same name.
        return "with_cfg_" + setting
    else:
        fail("Expected setting to be a Label or a string, got: {} ({})".format(repr(setting), type(setting)))

def get_attr_type(attr):
    if is_select(attr):
        values = [
            value
            for in_select, element in decompose_select_elements(attr)
            for value in (element.values() if in_select else [element])
        ]
    else:
        values = [attr]

    for value in values:
        attr_type = _get_type_as_attr_type(value)
        if attr_type:
            return attr_type

    # Empty lists, None, and selectors with no values use a string_list.
    return "string_list"

def _get_type_as_attr_type(value):
    if value == None:
        return None

    suffix = ""
    if is_list(value):
        if not value:
            return None
        inner_value = value[0]
        suffix = "_list"
    else:
        inner_value = value

    if is_string(inner_value):
        return "string" + suffix
    if is_label(inner_value):
        return "label" + suffix
    if is_int(inner_value):
        return "int" + suffix
    if is_bool(inner_value):
        return "bool"

    fail("Failed to determine type of '{}'".format(value))
