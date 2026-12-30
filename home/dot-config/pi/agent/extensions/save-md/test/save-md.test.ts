import assert from "node:assert/strict";
import { mkdir, mkdtemp, readFile, readdir, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import test, { afterEach, beforeEach, mock } from "node:test";

import { type Api, type AssistantMessage, InMemoryCredentialStore, type Model } from "@earendil-works/pi-ai";
import {
	discoverAndLoadExtensions,
	ExtensionRunner,
	ModelRegistry,
	ModelRuntime,
	SessionManager,
} from "@earendil-works/pi-coding-agent";

const extensionPath = join(dirname(fileURLToPath(import.meta.url)), "..", "index.ts");

const originalHome = process.env.HOME;
const savedAt = "2026-01-02T03-04-05";

beforeEach(() => {
	mock.timers.enable({ apis: ["Date"], now: new Date(2026, 0, 2, 3, 4, 5) });
});

afterEach(() => {
	mock.timers.reset();
	if (originalHome === undefined) delete process.env.HOME;
	else process.env.HOME = originalHome;
});

function notePath(home: string, description: string, model = "test-model"): string {
	return join(home, "Projects", "notes", `${savedAt}-${description}.${model}.md`);
}

function assistantMessage(markdown: string, model = "test-model"): AssistantMessage {
	return {
		role: "assistant",
		content: [{ type: "text", text: markdown }],
		api: "anthropic-messages",
		provider: "anthropic",
		model,
		usage: {
			input: 0,
			output: 0,
			cacheRead: 0,
			cacheWrite: 0,
			totalTokens: 0,
			cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0, total: 0 },
		},
		stopReason: "stop",
		timestamp: Date.now(),
	};
}

/** `reply` is what the stubbed model answers when asked for a description. */
async function createHarness(cwd: string, reply: AssistantMessage = assistantMessage("design")) {
	// os.homedir() follows HOME, so notes land in the temp directory.
	process.env.HOME = cwd;
	const sessionManager = SessionManager.inMemory(cwd);
	const loaded = await discoverAndLoadExtensions([extensionPath], cwd, join(cwd, ".agent"));
	assert.deepEqual(loaded.errors, []);
	const sentMessages: Array<{
		message: { customType: string; content: unknown; display: boolean };
		options?: { deliverAs?: "steer" | "followUp" | "nextTurn" };
	}> = [];
	loaded.runtime.sendMessage = (message, options) => {
		sentMessages.push({ message, options });
	};
	const modelRuntime = await ModelRuntime.create({
		credentials: new InMemoryCredentialStore(),
		modelsPath: null,
		allowModelNetwork: false,
	});

	const modelRegistry = new ModelRegistry(modelRuntime);
	const descriptionRequests: Array<Parameters<ModelRegistry["streamSimple"]>> = [];
	modelRegistry.streamSimple = (...request) => {
		descriptionRequests.push(request);
		return { result: async () => reply } as ReturnType<ModelRegistry["streamSimple"]>;
	};

	const runner = new ExtensionRunner(
		loaded.extensions,
		loaded.runtime,
		cwd,
		sessionManager,
		modelRegistry,
	);
	const notifications: Array<{ message: string; type?: "info" | "warning" | "error" }> = [];
	runner.setUIContext({
		...runner.getUIContext(),
		notify: (message, type) => notifications.push({ message, type }),
	});

	const activeModel = { provider: "anthropic", id: "active-model" } as Model<Api>;
	const saveMarkdown = async () => {
		const command = runner.getCommand("save-md");
		assert.ok(command, "/save-md should be registered");
		const ctx = Object.create(runner.createCommandContext(), { model: { value: activeModel } });
		await command.handler("", ctx);
	};

	return { activeModel, descriptionRequests, notifications, saveMarkdown, sentMessages, sessionManager };
}

test("user can save the latest assistant response as Markdown with /save-md", async () => {
	const cwd = await mkdtemp(join(tmpdir(), "pi-save-md-"));

	try {
		const { notifications, saveMarkdown, sentMessages, sessionManager } = await createHarness(cwd);
		const markdown = "# Design\n\n- Preserve **Markdown**\n\n```ts\nconst ready = true;\n```";
		sessionManager.appendMessage(assistantMessage(markdown));

		await saveMarkdown();

		const path = notePath(cwd, "design");
		assert.equal(await readFile(path, "utf8"), `${markdown}\n`);
		assert.deepEqual(notifications, [
			{ message: "Naming note...", type: "info" },
			{ message: `Saved Markdown to ${path}`, type: "info" },
		]);
		assert.deepEqual(sentMessages, [
			{
				message: {
					customType: "save-md",
					content: `Saved Markdown to ${path}`,
					display: true,
				},
				options: { deliverAs: "nextTurn" },
			},
		]);
	} finally {
		await rm(cwd, { recursive: true, force: true });
	}
});

test("saving does not rewrite the assistant's Markdown", async () => {
	const cwd = await mkdtemp(join(tmpdir(), "pi-save-md-"));

	try {
		const { saveMarkdown, sessionManager } = await createHarness(cwd);
		const markdown = "Paragraph with deliberate trailing space  \n\n";
		sessionManager.appendMessage(assistantMessage(markdown));

		await saveMarkdown();

		assert.equal(await readFile(notePath(cwd, "design"), "utf8"), markdown);
	} finally {
		await rm(cwd, { recursive: true, force: true });
	}
});

test("user cannot accidentally overwrite an existing Markdown file", async () => {
	const cwd = await mkdtemp(join(tmpdir(), "pi-save-md-"));

	try {
		const path = notePath(cwd, "design");
		await mkdir(dirname(path), { recursive: true });
		await writeFile(path, "existing content\n", "utf8");
		const { notifications, saveMarkdown, sessionManager } = await createHarness(cwd);
		sessionManager.appendMessage(assistantMessage("# Replacement"));

		await saveMarkdown();

		assert.equal(await readFile(path, "utf8"), "existing content\n");
		assert.deepEqual(notifications, [
			{ message: "Naming note...", type: "info" },
			{ message: `File already exists: ${path}`, type: "error" },
		]);
	} finally {
		await rm(cwd, { recursive: true, force: true });
	}
});

test("user saves the latest assistant response on the active branch", async () => {
	const cwd = await mkdtemp(join(tmpdir(), "pi-save-md-"));

	try {
		const { saveMarkdown, sessionManager } = await createHarness(cwd);
		const activeAssistantId = sessionManager.appendMessage(
			assistantMessage("# Active branch"),
		);
		sessionManager.appendMessage(assistantMessage("# Abandoned branch"));
		sessionManager.branch(activeAssistantId);

		await saveMarkdown();

		assert.equal(
			await readFile(notePath(cwd, "design"), "utf8"),
			"# Active branch\n",
		);
	} finally {
		await rm(cwd, { recursive: true, force: true });
	}
});

test("user is warned when the latest assistant response has no Markdown text", async () => {
	const cwd = await mkdtemp(join(tmpdir(), "pi-save-md-"));

	try {
		const { notifications, saveMarkdown, sessionManager } = await createHarness(cwd);
		sessionManager.appendMessage(assistantMessage("   "));

		await saveMarkdown();

		assert.deepEqual(await readdir(cwd), []);
		assert.deepEqual(notifications, [
			{ message: "The latest assistant response has no Markdown text", type: "warning" },
		]);
	} finally {
		await rm(cwd, { recursive: true, force: true });
	}
});

test("user is warned when there is no assistant response to save", async () => {
	const cwd = await mkdtemp(join(tmpdir(), "pi-save-md-"));

	try {
		const { notifications, saveMarkdown } = await createHarness(cwd);

		await saveMarkdown();

		assert.deepEqual(await readdir(cwd), []);
		assert.deepEqual(notifications, [
			{ message: "No assistant response to save", type: "warning" },
		]);
	} finally {
		await rm(cwd, { recursive: true, force: true });
	}
});

test("the active model names the note from its content, outside the chat session", async () => {
	const cwd = await mkdtemp(join(tmpdir(), "pi-save-md-"));

	try {
		const { activeModel, descriptionRequests, saveMarkdown, sessionManager } =
			await createHarness(cwd, assistantMessage("\n`Auth/Design v2.md`\nextra line"));
		sessionManager.appendMessage(assistantMessage("# Note", "openai/gpt-5.2:high"));

		await saveMarkdown();

		assert.equal(
			await readFile(notePath(cwd, "auth-design-v2", "openai-gpt-5.2-high"), "utf8"),
			"# Note\n",
		);
		assert.equal(descriptionRequests.length, 1);
		const [model, context, options] = descriptionRequests[0]!;
		assert.equal(model, activeModel);
		assert.match(JSON.stringify(context.messages), /# Note/);
		assert.equal(options?.sessionId, undefined);
	} finally {
		await rm(cwd, { recursive: true, force: true });
	}
});

test("an overlong description is cut at a word boundary", async () => {
	const cwd = await mkdtemp(join(tmpdir(), "pi-save-md-"));

	try {
		const { saveMarkdown, sessionManager } = await createHarness(
			cwd,
			assistantMessage("word ".repeat(40)),
		);
		sessionManager.appendMessage(assistantMessage("# Note"));

		await saveMarkdown();

		await readFile(notePath(cwd, Array(12).fill("word").join("-")), "utf8");
	} finally {
		await rm(cwd, { recursive: true, force: true });
	}
});

test("the note is still saved, named by its first line, when the model fails", async () => {
	const cwd = await mkdtemp(join(tmpdir(), "pi-save-md-"));

	try {
		const { notifications, saveMarkdown, sessionManager } = await createHarness(cwd, {
			...assistantMessage(""),
			stopReason: "error",
			errorMessage: "offline",
		});
		sessionManager.appendMessage(assistantMessage("# Release Plan\n\nShip it."));

		await saveMarkdown();

		assert.equal(
			await readFile(notePath(cwd, "release-plan"), "utf8"),
			"# Release Plan\n\nShip it.\n",
		);
		assert.deepEqual(notifications[1], {
			message: 'Could not generate a note description (offline); using "release-plan"',
			type: "warning",
		});
	} finally {
		await rm(cwd, { recursive: true, force: true });
	}
});
