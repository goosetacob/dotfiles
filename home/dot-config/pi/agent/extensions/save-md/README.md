# save-md

Pi extension that saves the latest assistant response on the active session branch as Markdown.

## Usage

```text
/save-md
```

This writes `~/Projects/notes/${TIMESTAMP}-${description}.${model}.md`, creating the directory if needed. For example:

```text
~/Projects/notes/2026-12-30T14-05-09-auth-design.claude-opus-5-6.md
```

- `TIMESTAMP` is the local time of the save.
- `description` is a 2 to 5 word summary written by the active model. If that request fails or takes over 30 seconds, the first line of the response is used instead, with a warning.
- `model` is the model that wrote the saved response, with slashes and other unsafe characters replaced by dashes.

The extension preserves the assistant's Markdown text, excludes thinking and tool-call blocks, and refuses to overwrite an existing file. After saving, it queues the saved path as a visible custom message in the agent's next-turn context.
