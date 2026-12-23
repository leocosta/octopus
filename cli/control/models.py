"""Model selection for launched agents.

`claude --model` accepts tier aliases (`opus`, `sonnet`, `haiku`) and maps each
to a current model, so Octopus passes them through instead of keeping its own
table of versioned IDs. A full model ID is also passed through, to pin a version.
"""

DEFAULT_MODEL = "sonnet"
