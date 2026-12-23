<p align="center">
  <img src="Assets/InferraxUI.png" width="116" alt="Inferrax UI app icon">
</p>

# Inferrax UI

**Run language models on your Mac, chat from the menu bar, and serve a local API to your other apps.**

Inferrax UI is a free, open-source SwiftUI app by **Erfan Reed** for Apple silicon. The app bundles [Inferrax](https://github.com/erfanzar/inferrax), the Rust and Metal inference engine by **Erfan Zare Chavoshi**. Choose a model and send your first message without installing a CLI, Python or a separate server.

**[Download Inferrax UI 0.3.3 for macOS (.zip)][download]** · [Release notes](https://github.com/fellowgeek/inferrax-ui/releases/tag/0.3.3)

Signed with Apple Developer ID · Apple silicon · macOS 15 or later

[Get started](#get-started) · [Choose a model](#choose-a-model) · [Local API](#local-api) · [Build from source](#build-from-source)

[download]: https://github.com/fellowgeek/inferrax-ui/releases/download/0.3.3/Inferrax.UI.app.zip

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/chat-dark.png">
  <img src="docs/screenshots/chat.png" alt="Inferrax UI answering a Swift question, with highlighted code, token usage, generation speed and engine memory">
</picture>

*Qwen4 35B A3B on an Apple M5 Max with greedy decoding and DFlash2. The first run averaged 79.2 tok/s. The screenshot shows the fastest of five runs on the same prompt, 357.7 tok/s with a warm cache.*

*[Light appearance](docs/screenshots/chat.png) · [Dark appearance](docs/screenshots/chat-dark.png)*

## Get started

You need an **Apple silicon Mac** running **macOS 15 or later**, a compatible Metal runtime, and enough storage and unified memory for your model. The app includes the engine. Model weights are a separate download. Once you have a complete local model, you can chat offline.

1. [Download the signed app][download] and double-click `Inferrax.UI.app.zip` to extract it. Drag **Inferrax UI** into **Applications** and open it.
2. Click **Browse models**. For a first run, download **Qwen3.5 2B**. Choose **0.8B** for the smallest download, or **Add folder** if you already have a compatible model.
3. Click **Open chat**. Confirm the model name below the message field, type a question, and press **Return**. The first message starts the local server and loads the model, which can take a moment.
4. Close the window when you're done. The app stays in the menu bar. Click the monochrome Inferrax icon to reopen the window, or right-click it for **New Chat**, **Local API**, **About Inferrax UI** and **Quit**.

The chat window stays open when you switch apps. Drag its title bar to move it. Double-click the title or the space beside it to fill the available desktop without entering full screen. Double-click again to restore its previous size.

## Choose a model

Open **Model library** from the toolbar or choose **Manage models** in the model picker. Click a model name to review its publisher and license before downloading.

![Model library showing an installed checkpoint, three starter models, download sizes and import options](docs/screenshots/library.png)

| Starter model | Download | When to choose it |
| --- | ---: | --- |
| Qwen3.5 0.8B | 645 MB | Try the app with the smallest download. |
| Qwen3.5 2B | 1.74 GB | Start here for everyday questions. |
| Qwen3.5 4B | 3.05 GB | Try a larger model if you have more memory available. |

These sizes describe downloads. Running a model also uses memory for the context window and inference. Start with a smaller model and a shorter context if memory is tight.

### Download another model from Hugging Face

1. Look for a **4-bit MLX** checkpoint with SafeTensors weights. The app recognizes Qwen3.5, Qwen3-Next, Qwen4 MoE and Mistral Large 5 text configurations. GGUF and Ollama files are unsupported.
2. Choose **From Hugging Face…** and paste a public model page URL or repository ID, such as `mlx-community/Qwen3.5-9B-4bit`.
3. Click **Check model**. Review the download size and follow **Review model and license** to check the source. This checks the repository metadata and configuration. Whether the model runs depends on its weights and your hardware.
4. Click **Download**, then **Use model**. The app pins the repository revision and checks the downloaded weights against the published SHA-256 values.

### Use an existing model

Choose **Add folder…** and select the folder containing `config.json`, `tokenizer.json` and `model.safetensors`. A sharded checkpoint needs `model.safetensors.index.json` and **every shard** listed in that index. Use a folder with regular files. A cache containing only symbolic links will fail validation.

The app reads imported models in place and also scans `~/.cache/inferrax/models` at launch. Use the folder button to reveal a checkpoint in Finder. Stop any server using it before moving or deleting files. Inferrax memory-maps the weights while running.

## Chat and history

| Action | How to do it |
| --- | --- |
| Send a message or insert a line break | **Return** to send, **Shift–Return** for a new line |
| Start a conversation | **⌘N** or the pencil button |
| Find a previous reply | Click the clock and search the conversation text |
| Delete a chat | Open history, click the trash button and confirm |
| Change models | Choose a model below the message field. The next message loads it. |
| Open settings | **⌘,** or the gear button |
| Close the window or quit | **⌘W** closes the window. **⌘Q** quits the app and stops a server it started. |

Replies render Markdown as they stream, including headings, emphasis, links, nested lists, quotes, tables and inline code. Wide tables and code blocks scroll horizontally. Copy a whole reply to keep the original Markdown, or use a code block's copy button for just the source.

In **Settings → General**, select **System**, **Light** or **Dark**. To start quietly in the menu bar, move the app into Applications, enable **Launch at login** and click **Done**. If macOS requests approval, click **Open Login Items…**. The model loads when you chat or start the API.

### Read the status indicators

- **Context** shows tokens used by the latest turn against the selected window. It includes the prompt, earlier messages, system instructions, reasoning and answer. Unsent text is excluded.
- **Tokens per second** measures generation from the first output to the engine's usage event. Model loading and the wait for the first token are excluded. Very short replies may finish before a reliable rate is available.
- **≈** marks a live estimate. The app updates it with engine counts when the reply finishes.
- **Memory** is the engine process's physical footprint in GiB, sampled every two seconds while connected. The footer also identifies active decoding modes such as DFlash2 or Sampling.

## Chat settings

Open **Settings → Chat** or click the context indicator below the message field. Click **Done** to save. If a change requires restarting the server, the button reads **Apply & reconnect**. Finish active requests first.

![Chat settings with a 32K context, a 2048-token reply limit, sampling controls, a fixed seed and system instructions](docs/screenshots/decoding.png)

| Control | What it changes |
| --- | --- |
| Context window | The combined prompt and output budget. Choose a 4K–128K preset or enter 1,024–131,072 tokens, subject to the model's limit. Larger windows can increase memory use. |
| Maximum reply | The output budget, initially 2,048 tokens. It must be smaller than the context window and at most 65,536 tokens. |
| Thinking | Requests reasoning from supported models. The brain button in the composer toggles it too. |
| System instructions | Guidance for chat messages sent from this app. API clients supply their own instructions. |

**Thinking and the final answer share the reply budget.** If the model spends the whole budget reasoning, expand the reasoning section or choose **Retry without thinking**. This replaces the reply for that turn and preserves your global preference. You can also retry while the model is still thinking.

### Greedy, sampling and repeatability

**Greedy** is the default. It selects the highest-scoring token at each step. Choose **Sampling** for more variety.

| Sampling control | Default | Effect |
| --- | ---: | --- |
| Temperature | 0.8 | Higher values give less likely tokens a greater chance. |
| Top K | 40 | Keep up to this many candidates before applying Top P. Zero removes the limit. |
| Top P | 0.95 | Keep the smallest set of candidates reaching this probability mass. One keeps all remaining candidates. |
| Seed | Random | Enter a signed 64-bit integer, including zero, or click the dice to generate a fixed seed. Clear the field for a fresh seed each time. |

To compare runs, use **Regenerate** on the same turn with the same model, settings and seed. Sending the prompt again in an existing chat changes the conversation the model sees. Hardware, engine builds and model revisions can also affect results.

### DFlash2 acceleration

With a compatible Qwen4 35B A3B checkpoint, **Chat settings** offers an optional **790 MB** RadixArk draft model. Download it, enable **DFlash2 acceleration** and apply the change. The engine verifies tokens suggested by the smaller MXFP4 draft model for greedy chat and API requests. Sampled requests bypass speculative decoding and prefix reuse. Speed varies with hardware, prompt and context.

## Local API

Use the same model in chat and in tools that accept a custom OpenAI or Anthropic base URL. The server runs on your Mac and supports both protocols at once.

![Dark mode Local API panel showing the server control, port, base URL, protocol selector and copyable request](docs/screenshots/local-api.png)

1. Select a model, then click **Local API** in the footer or open **Settings → Local API**.
2. Keep port `18085` or choose a free port. Click **Start server** or **Apply & start** and wait for **Running**. Sending a chat message starts the same server automatically.
3. Select **OpenAI** or **Anthropic** to change the example. Copy the base URL and enter the **full model folder name** shown in the panel as the model ID. The example request already includes both values.

| Client setting | OpenAI-compatible | Anthropic-compatible |
| --- | --- | --- |
| Default base URL | `http://127.0.0.1:18085/v1` | `http://127.0.0.1:18085` |
| Request path relative to base URL | `/chat/completions` | `/v1/messages` |
| API key | Leave blank or enter `local` | Leave blank or enter `local` |

The server listens on loopback and requires no authentication. Other processes on your Mac can send requests. The value `local` is a placeholder for clients that require a key.

### Try a request

These examples use the 2B starter model and the default port. If you chose another model, copy its ID from the panel or run `curl http://127.0.0.1:18085/v1/models`. To check server status, run `curl http://127.0.0.1:18085/health`.

**OpenAI chat completions**

```sh
curl http://127.0.0.1:18085/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{
    "model": "Qwen3.5-2B-4bit",
    "messages": [{"role": "user", "content": "Say hello in five words."}],
    "max_tokens": 64
  }'
```

**Anthropic messages**

```sh
curl http://127.0.0.1:18085/v1/messages \
  -H 'Content-Type: application/json' \
  -d '{
    "model": "Qwen3.5-2B-4bit",
    "messages": [{"role": "user", "content": "Say hello in five words."}],
    "max_tokens": 64
  }'
```

The app's chat preferences apply only to its own requests. For streamed output, add `"stream": true` to the request body. To sample with the bundled engine, add `"temperature": 0.8, "top_k": 40, "top_p": 0.95, "seed": 42`. Omitting temperature or setting it to zero selects greedy decoding. A seed alone has no effect in greedy mode.

### Server lifetime

| Footer status | What it means |
| --- | --- |
| Stopped | The next message or **Start server** loads the selected model. |
| Starting… | The engine is loading weights. Larger models may take longer. |
| Running | Inferrax UI owns the process. Closing the window keeps it running. **Stop server** or quitting the app stops it. |
| Connected | The app found a compatible Inferrax process on the configured port. **Disconnect** and quitting leave that process running. |

Switching models stops the app's server or disconnects an external one. Changing the context window, port or DFlash2 setting while connected triggers a reconnect and can interrupt requests.

## Storage and privacy

Chat generation runs locally. The model browser contacts Hugging Face to check repositories and download files. Links to model pages open in your browser.

| Data | Location |
| --- | --- |
| Conversations and saved reasoning | `~/Library/Application Support/Inferrax/Chats.json` |
| Downloaded checkpoints and draft weights | `~/Library/Application Support/Inferrax/Models/` |
| Models discovered in the Inferrax cache | `~/.cache/inferrax/models/` |
| Imported models | The original folders you selected |
| Preferences, system instructions and folder references | macOS user defaults for `com.inferrax.mac` |

Chat history and system instructions are stored in plain text. Avoid including secrets in prompts. Removing a conversation from history leaves the model files intact.

## Troubleshooting

| Symptom | Try this |
| --- | --- |
| A folder won't import | Choose the directory containing `config.json`. Check the tokenizer, weight index and every shard. Verify the model is a supported MLX checkpoint. |
| The model won't load | Try a smaller model and a 4K or 8K context. Check that you have enough free unified memory. |
| A reply stops during reasoning | Choose **Retry without thinking** or increase **Maximum reply**. Start a new chat if the context is full. |
| The port is already in use | A matching Inferrax server can be reused. For a different model, context or service, choose another port and update your client. |
| A client gets a missing model or route error | Check the exact model ID, port and base URL. Include `/v1` once in the complete request path. |
| Sampling is unavailable | An older external server may only support greedy decoding. Choose a free port to start the bundled engine. |
| Launch at login needs approval | Move the app to Applications and use **Settings → General → Open Login Items…**. |

## Build from source

Use an Apple silicon Mac with full Xcode 16 or newer, Swift 6, Python 3, and Rust 1.87 or newer with Cargo. Python collects dependency notices during packaging. End users only need the packaged app and their model.

Run the commands below from the folder containing `Inferrax UI.xcodeproj` and `build.sh`. Quit other copies of Inferrax UI before testing a new build so two instances do not write to the same history file.

### Locate the engine

When this folder is inside the Inferrax repository, the build uses the parent directory. For a standalone checkout of Inferrax UI, place the engine alongside it and point `INFERRAX_SOURCE` at the engine root. If you already have that checkout, skip the clone.

```sh
git clone https://github.com/erfanzar/inferrax.git ../inferrax
git -C ../inferrax checkout --detach 1d607efb75a10c2f79d31a4859f3db6b36f7d7c0
export INFERRAX_SOURCE="$(cd ../inferrax && pwd)"
```

The build applies [the sampling patch](Engine/sampling.patch) and [sampling implementation](Engine/sampling.rs) to a temporary copy of [the tested engine revision](https://github.com/erfanzar/inferrax/tree/1d607efb75a10c2f79d31a4859f3db6b36f7d7c0). Your original CLI sources stay unchanged. Review the patch when updating the engine revision.

### Run in Xcode

1. Open **Inferrax UI.xcodeproj** and select the **Inferrax UI** scheme and **My Mac**.
2. For a standalone checkout, add `INFERRAX_SOURCE` as a user-defined **Build Setting** on the app target. Use the absolute path to the engine directory. Xcode opened from Finder may not inherit shell variables.
3. Press **⌘R**. The app target builds the engine in release mode even for Swift debug builds. The first build can take several minutes.

### Build an app and disk image

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
./build.sh --dmg
(cd dist && shasum -a 256 -c "Inferrax UI.dmg.sha256")
open "dist/Inferrax UI.app"
```

Omit `--dmg` for just the app. Set `CONFIGURATION=debug` for a Swift debug build. The script bundles the engine, icons, license and dependency notices, then signs the helper and app locally. The standalone app has no runtime dependency on the source tree. Use the Xcode target or the packaging script to run the complete app. A plain `swift build` compiles the Swift executable alone.

To supply a prebuilt helper, set `INFERRAX_BINARY` and `INFERRAX_NOTICES` to absolute paths to the matching Apple silicon executable and dependency notices. These can also be Xcode build settings. Sampling requires a helper that reports `supports_sampling` on `/health`.

### Tests

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
bash Engine/build.sh --test
```

The optional integration test uses an existing checkpoint. Set the model path to a complete folder on your Mac and select a free port.

```sh
INFERRAX_TEST_MODEL="$HOME/Library/Application Support/Inferrax/Models/Qwen3.5-2B-4bit" \
INFERRAX_TEST_BINARY="$PWD/dist/Inferrax UI.app/Contents/MacOS/inferrax-server" \
INFERRAX_TEST_PORT=49172 \
swift test
```

It checks server startup, attaching to an existing server, streaming, token counts, memory reporting, configuration mismatches, restarts and shutdown. On compatible Qwen4 checkpoints it also checks seeded sampling, a reasoning-only reply and direct retry. Tests use temporary history and do not download weights.

### Packaging and release

- The app icon comes from [Assets/InferraxUI.png](Assets/InferraxUI.png), a 1024 × 1024 PNG. Both build paths generate the icon sizes. The menu bar uses a monochrome [template symbol](Sources/InferraxApp/Identity.swift) that macOS tints automatically.
- Local builds use ad hoc signing. For distribution, set `SIGN_IDENTITY` to your Developer ID Application identity and run `./build.sh --dmg`. Notarize and staple the disk image, then regenerate the checksum for the final file.
- Check the bundle identifier, version and minimum OS. Test installation and first launch on a clean Mac, verify the catalog and review the bundled license and third-party notices. Keep model weights out of the release.
- Publish the signed app as a ZIP or disk image alongside the source and matching checksum. Update the version, download link, release notes link and installation steps above. The generated `dist/` and `.build/` directories are excluded from version control.

## Credits and license

**Inferrax UI** is by **Erfan Reed**. The [Inferrax engine and original logo](https://github.com/erfanzar/inferrax) are by **Erfan Zare Chavoshi**. The app uses an adapted version of the logo.

Inferrax UI is available under the [MIT License](LICENSE). Open **About Inferrax UI → Licenses** to locate the bundled license and third-party notices. Each model has its own license, available on its publisher's model page.
