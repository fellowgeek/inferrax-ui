<p align="center">
  <img src="Assets/InferraxUI.png" width="116" alt="Inferrax UI app icon">
</p>

# Inferrax UI

**Run language models on your Mac, chat from the menu bar, and serve a local API to your other apps.**

Inferrax UI is a free, open-source SwiftUI app by **Erfan Reed** for Apple silicon. The app bundles [Inferrax](https://github.com/erfanzar/inferrax), the Rust and Metal inference engine by **Erfan Zare Chavoshi**. Choose a model and send your first message without installing a CLI, Python or a separate server.

**[Install with Homebrew](#install-with-homebrew)** · **[Download the latest signed ZIP][latest-download]** · [Latest release notes](https://github.com/fellowgeek/inferrax-ui/releases/latest) · [All releases](https://github.com/fellowgeek/inferrax-ui/releases)

Apple silicon · macOS 15 or later

**[New in 0.6.0](docs/releases/0.6.0.md)** · Watch [live telemetry](#live-telemetry) while a reply streams, or [start the local API automatically](#start-the-api-on-launch) when you open Inferrax UI.

<p align="center">
  <a href="https://youtu.be/MRnsRNlB7PA">
    <img src="https://i.ytimg.com/vi/MRnsRNlB7PA/maxresdefault.jpg" width="640" alt="Is Inferrax the Best Way to Run Local LLMs on Mac?">
    <br>
    <strong>▶ Watch the Qwen4 setup and speed test on YouTube (2:27)</strong>
  </a>
</p>

[Get started](#get-started) · [Choose a model](#choose-a-model) · [Local API](#local-api) · [Build from source](#build-from-source)

[latest-download]: https://github.com/fellowgeek/inferrax-ui/releases/latest/download/Inferrax.UI.app.zip

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/chat-dark.png">
  <img src="docs/screenshots/chat.png" alt="Inferrax UI answering a Swift question, with highlighted code, token usage, generation speed and a read-aloud button">
</picture>

*Qwen4 35B A3B on an Apple M5 Max with greedy decoding and DFlash2. The first run averaged 79.2 tok/s. The screenshot shows the fastest of five runs on the same prompt, 357.7 tok/s with a warm cache.*

*[Light appearance](docs/screenshots/chat.png) · [Dark appearance](docs/screenshots/chat-dark.png)*

## Get started

You need an **Apple silicon Mac** running **macOS 15 or later**, a compatible Metal runtime, and enough storage and unified memory for your model. The app includes the engine. Model weights are a separate download. Once you have a complete local model, you can chat offline.

### Install with Homebrew

If you use [Homebrew](https://brew.sh/), run this command in Terminal.

```sh
brew install --cask fellowgeek/tap/inferrax-ui
```

### Install from the ZIP

Alternatively, [download the latest signed app][latest-download] and double-click `Inferrax.UI.app.zip` to extract it. Drag **Inferrax UI** into **Applications**.

### Start your first chat

1. Open **Inferrax UI** from **Applications**.
2. Click **Browse models**. For a first run, download **Qwen3.5 2B**. Choose **0.8B** for the smallest download, or **Add folder** if you already have a compatible model.
3. Click **Open chat**. Confirm the model name below the message field, type a question, and press **Return**. The first message starts the local server and loads the model, which can take a moment.
4. Close the window when you're done. The app stays in the menu bar. Click the monochrome Inferrax icon to reopen the window, or right-click it for **New Chat**, **Local API**, **About Inferrax UI** and **Quit**.

The chat window stays open when you switch apps. Drag its title bar to move it. Double-click the title or the space beside it to fill the available desktop without entering full screen. Double-click again to restore its previous size.

## Choose a model

Open **Model library** from the toolbar or choose **Manage models** in the model picker. Click a model name to review its publisher and license before downloading.

![Model library showing an installed checkpoint, five built-in models, download sizes and import options](docs/screenshots/library.png)

| Built-in model | Download | When to choose it |
| --- | ---: | --- |
| Qwen3.5 0.8B | 645 MB | Try the app with the smallest download. |
| Qwen3.5 2B | 1.74 GB | Start here for everyday questions. |
| Qwen3.5 4B | 3.05 GB | Try a larger model if you have more memory available. |
| [Gemma 3 4B](https://huggingface.co/ggml-org/gemma-3-4b-it-GGUF) | 3.34 GB | Chat about images or text. Includes the image encoder. |
| [Qwen4 35B A3B](https://huggingface.co/lmstudio-community/Qwen4-35B-A3B-MLX-4bit) | 32.15 GB | Run a larger MLX model with optional DFlash2 acceleration. |

### Inferrax RAX models

Open **Model library → Inferrax RAX models** or paste [the Inferrax community link](https://huggingface.co/Inferrax) into **From Hugging Face…**. Click **Download** beside a model and confirm the size. After verification, click **Open chat**. Pasting a listed model’s URL uses the same pinned release and local folder. If you already have the model, its link takes you straight to **Open chat**.

| Model | Download | Included files |
| --- | ---: | --- |
| [Muse Glimmer 1.5 30B](https://huggingface.co/Inferrax/Muse-Glimmer-1.5-30B-rax) | 22.98 GB | Five RAX shards and a DFlash2 draft |
| [Inkling 2 Mini](https://huggingface.co/Inferrax/Inkling-2-Mini-rax) | 18.94 GB | DFlash2 draft and MTP weights |
| [Qwen4 35B A3B](https://huggingface.co/Inferrax/Qwen4-35B-A3B-rax) | 32.95 GB | DFlash2 draft, separate from the MLX download |
| [Mistral Large 5 95B A7B](https://huggingface.co/Inferrax/Mistral-Large-5-95B-A7B-mxfp4-rax) | 48.25 GB | MXFP4 weights |
| [DeepSeek V4.1 Flash](https://huggingface.co/Inferrax/DeepSeek-V4.1-Flash-1.4bit-rax) | 304.65 GB | RAX shards and SSD Engram tables |

These sizes describe downloads. Running a model also uses memory for the context window and inference. Start with a smaller model and a shorter context if memory is tight.

### Download another model from Hugging Face

1. Choose a supported sharded **RAX** checkpoint or a quantized **MLX** checkpoint with SafeTensors weights. For MLX, the app recognizes Qwen3.5, Qwen3-Next, Qwen4 MoE and Mistral Large 5 text configurations. GGUF support is limited to the built-in Gemma 3 model. Arbitrary GGUF and Ollama imports are unsupported.
2. Choose **From Hugging Face…** and paste a public model page URL or repository ID, such as `mlx-community/Qwen3.5-9B-4bit`.
3. Click **Check model**. Review the download size and follow **Review model and license** to check the source. This checks the repository metadata and configuration. Whether the model runs depends on its weights and your hardware.
4. Click **Download**, then **Use model**. The app pins the repository revision and checks the downloaded weights against the published SHA-256 values.

### Use an existing model

Choose **Add folder…** and select the folder containing `config.json` and `tokenizer.json`. For RAX, keep `manifest.rax.json`, every listed shard and the companion files together. Preserve the `draft/` or `engram/` subfolders when included. For MLX, include `model.safetensors` or `model.safetensors.index.json` with every shard listed in that index. Use a folder with regular files. A cache containing only symbolic links will fail validation.

The app reads imported models in place and also scans `~/.cache/inferrax/models` at launch. Use the folder button to reveal a checkpoint in Finder. Stop any server using it before moving or deleting files. Inferrax memory-maps the weights while running.

## Chat and history

| Action | How to do it |
| --- | --- |
| Send a message or insert a line break | **Return** to send, **Control–Return** or **Shift–Return** for a new line |
| Start a conversation | **⌘N** or the pencil button |
| Find a previous reply | Click the clock and search the conversation text |
| Delete one or all chats | Open history, click the trash button or **Delete All…** and confirm. Delete All includes chats outside the search results. |
| Listen to a reply | Click the speaker beside a completed reply. Click the stop button to end playback. |
| Attach images | With an image-capable model selected, click the image button in the composer. Review or remove the previews before sending. |
| Change models | Choose a model below the message field. The next message loads it. |
| Monitor a reply | Click the waveform beside **Model library** to open [Telemetry](#live-telemetry). Click it again to return to chat. |
| Open settings | **⌘,** or the gear button |
| Close the window or quit | **⌘W** closes the window. **⌘Q** quits the app and stops a server it started. |

Replies render Markdown as they stream, including headings, emphasis, links, nested lists, quotes, tables and inline code. Wide tables and code blocks scroll horizontally. Copy a whole reply to keep the original Markdown, or use a code block's copy button for just the source.

Read aloud uses the macOS `say` command and skips reasoning and code blocks. History timestamps reflect when you opened the history panel.

For image input, download **Gemma 3 4B** in **Model library → Built-in models**, click **Open chat**, and use the image button beside the send button. You can attach a picture to your first message. Gemma runs locally with the bundled llama.cpp server. For Inferrax checkpoints, the app displays the image button after connecting if the engine reports image support. The app saves JPEG copies up to 2,048 pixels on the longest side with the chat and includes them in subsequent requests. To switch to a text-only model, start a new chat.

In **Settings → General**, select **System**, **Light** or **Dark**. The [Telemetry](#live-telemetry) panel stays dark in all three modes.

### Read the status indicators

- **Context** shows tokens used by the latest turn against the selected window. It includes the prompt, earlier messages, system instructions, reasoning and answer. Unsent text is excluded.
- **Tokens per second** measures generation from the first output to the engine's usage event. Model loading and the wait for the first token are excluded. Very short replies may finish before a reliable rate is available.
- **≈** marks a live estimate. The app updates it with engine counts when the reply finishes.
- **Memory** shows the Inferrax process’s physical footprint in GiB, sampled every two seconds. This indicator is unavailable for Gemma. The footer also identifies active decoding modes such as DFlash2 or Sampling.

## Live telemetry

Click the **Telemetry** waveform beside **Model library** in the toolbar. If the local API is stopped, click **Start server**. You can switch back to chat at any time without interrupting a reply.

![Inferrax UI showing Qwen4 generating a reply with live throughput and memory charts, cache meters and recent API requests](docs/screenshots/telemetry.png)

*Qwen4 35B A3B with DFlash2. The cyan row shows the active request. The three rows below it show completed requests.*

- **Throughput** and **Unified memory** show about 24 seconds of activity. The average speed excludes idle samples.
- **Subsystem telemetry** shows how much of the expert and prefix caches the engine uses and how often it accepts draft tokens.
- **Live neural stream** lists active requests and up to 32 recent completions from chat and other local clients. Compare **TTFT** (time to first token) with **TOK/S** (generation speed) to see whether the wait came before the reply started or while it streamed. Completion times are in UTC.

The dashboard requires an Inferrax server with telemetry support. If a connected server lacks it, choose an unused port in **Local API** to start the bundled server. Gemma uses llama.cpp and has no Inferrax dashboard.

## Chat settings

Open **Settings → Chat** or click the context indicator below the message field. Switch between **General**, **Chat** and **Local API** in the sidebar. In narrow windows, click the section title to open the same choices. Valid changes save immediately. Changes to the port, context window or DFlash2 reconnect the server after you pause typing and any active chat reply finishes.

![Chat settings with a 32K context, a 16,384-token reply limit, sampling controls, a fixed seed and system instructions](docs/screenshots/decoding.png)

| Control | What it changes |
| --- | --- |
| Context window | The combined prompt and output budget. Choose a 4K–128K preset or enter 1,024–131,072 tokens, subject to the model's limit. Larger windows can increase memory use. |
| Maximum reply | New installations default to 16,384 tokens. Upgrades keep your saved limit. Choose 1–65,536 tokens. The app limits each reply to the available context after counting the prompt. |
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

With Muse Glimmer, Inkling 2 Mini or Qwen4 in RAX format, enable **DFlash2 acceleration** in **Settings → Chat** to use the included draft. Compatible Qwen4 35B A3B MLX checkpoints use a separate **790 MB** RadixArk download. The engine verifies tokens suggested by the draft for greedy chat and API requests. Sampled requests bypass speculative decoding and prefix reuse. Speed varies with hardware, prompt and context.

## Local API

Use the same model in chat and in tools that accept a custom OpenAI or Anthropic base URL. The server runs on your Mac. RAX and MLX models use Inferrax and Gemma uses llama.cpp. App-launched Inferrax servers run offline with the persistent disk cache disabled. The examples below use Inferrax.

![Dark mode Local API panel showing the server control, port, base URL, protocol selector and copyable request](docs/screenshots/local-api.png)

1. Select a model, then click **Local API** in the footer or open **Settings → Local API**.
2. Keep port `18085` or choose a free port. Click **Start server** and wait for **Running**. Sending a chat message starts the same server automatically.
3. Select **OpenAI** or **Anthropic** to change the example. Copy the base URL and enter the **full model folder name** shown in the panel as the model ID. The example request already includes both values.

| Client setting | OpenAI-compatible | Anthropic-compatible |
| --- | --- | --- |
| Default base URL | `http://127.0.0.1:18085/v1` | `http://127.0.0.1:18085` |
| Request path relative to base URL | `/chat/completions` | `/v1/messages` |
| API key | Leave blank or enter `local` | Leave blank or enter `local` |

The server listens on loopback and requires no authentication. Other processes on your Mac can send requests. The value `local` is a placeholder for clients that require a key.

### Start the API on launch

Choose a model, then open **Settings → General**. The two switches work independently.

| Setting | What happens |
| --- | --- |
| **Launch at login** | Inferrax UI opens quietly in the menu bar when you sign in. Move the app to Applications first. If macOS requests approval, click **Open Login Items…**. |
| **Start API server on launch** | The next time the app launches, it loads the selected model on the saved port or connects to a matching Inferrax server. This is off by default. |

Enable both to start the server in the background at login. If the saved model is missing, the app leaves the API stopped and asks you to choose a model. Reopening the window after **Stop server** does not restart it.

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

The app's chat preferences apply only to its own requests. For streamed output, add `"stream": true` to the request body. To sample with Inferrax, add `"temperature": 0.8, "top_k": 40, "top_p": 0.95, "seed": 42`. Omitting temperature or setting it to zero selects greedy decoding in Inferrax. A seed alone has no effect in greedy mode.

### Server lifetime

| Footer status | What it means |
| --- | --- |
| Stopped | The next message or **Start server** loads the selected model. |
| Starting… | The engine is loading weights. Larger models may take longer. |
| Running | Inferrax UI owns the process. Closing the window keeps it running. **Stop server** or quitting the app stops it. |
| Connected | The app found a compatible Inferrax process on the configured port. **Disconnect** and quitting leave that process running. |

Switching models stops the app's server or disconnects an external one. Changing the context window, port or DFlash2 setting schedules a reconnect after the current chat reply. This can interrupt requests from other apps.

## Storage and privacy

Chat generation runs locally. The model browser contacts Hugging Face to check repositories and download files. Links to model pages open in your browser.

While the bundled Inferrax server runs, it keeps a short performance history in memory so you can open Telemetry after a reply finishes. Other processes on this Mac can read the model name, settings, request paths, token counts and timings through the local `/telemetry` endpoint. It excludes prompts, replies and images. The app does not send these metrics off your Mac. Stopping the server clears its performance history.

| Data | Location |
| --- | --- |
| Conversations, attached images and saved reasoning | `~/Library/Application Support/Inferrax/Chats.json` |
| Downloaded checkpoints and draft weights | `~/Library/Application Support/Inferrax/Models/` |
| Models discovered in the Inferrax cache | `~/.cache/inferrax/models/` |
| Imported models | The original folders you selected |
| Preferences, system instructions and folder references | macOS user defaults for `com.inferrax-ui.mac` |

The app stores chat history, image copies and system instructions without additional encryption. Avoid including secrets in prompts. Removing a conversation from history leaves the model files intact.

### Upgrading Inferrax UI

Quit the old app with **⌘Q** before replacing it in Applications. Both versions use the same chat and model folders. Running both at once can overwrite changes to chat history.

If you’re upgrading from **0.3.3**, the bundle ID changed from `com.inferrax.mac` to `com.inferrax-ui.mac`. On first launch, the app copies missing preferences for settings, the selected model and imported folders from the old ID. It preserves preferences already saved under the new ID. If you use **Launch at login**, check it in **Settings → General** after upgrading.

## Troubleshooting

| Symptom | Try this |
| --- | --- |
| A Muse Glimmer link is marked unsupported | Check **About Inferrax UI**. RAX support starts with 0.5.0. Paste the model page URL or repository ID in **From Hugging Face…**. |
| A Hugging Face lookup times out | Check your connection and firewall rules for Inferrax UI. If you already have the complete model, choose **Add folder** to use it offline. |
| A folder won't import | Choose the directory containing `config.json`. Check the tokenizer, weight index and every shard. For RAX, check the manifest and companion folders. For MLX, check the SafeTensors index. |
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
git -C ../inferrax checkout --detach a44f43da0a2c197ddbda3e8ff3c991eb05cd4693
export INFERRAX_SOURCE="$(cd ../inferrax && pwd)"
```

The first build downloads the [llama.cpp b13681 Apple silicon release](https://github.com/ggml-org/llama.cpp/releases/tag/b13681) and verifies its pinned SHA-256 digest. Both build paths package the local server, its libraries and license. Model weights are downloaded separately from the app.

The build applies [the sampling patch](Engine/sampling.patch), [sampling implementation](Engine/sampling.rs), [Muse direct replies](Engine/muse.patch) and [live telemetry](Engine/telemetry.patch) to a temporary copy of [Inferrax 0.2.0 at the tested revision](https://github.com/erfanzar/inferrax/tree/a44f43da0a2c197ddbda3e8ff3c991eb05cd4693). Your original CLI sources stay unchanged. Review the patches when updating the engine revision. With Thinking off and no tools, the bundled server starts Muse replies in the answer channel so a short reply budget can cover the answer.

### Run in Xcode

1. Open **Inferrax UI.xcodeproj** and select the **Inferrax UI** scheme and **My Mac**.
2. For a standalone checkout, add `INFERRAX_SOURCE` as a user-defined **Build Setting** on the app target. Use the absolute path to the engine directory. Xcode opened from Finder may not inherit shell variables.
3. Press **⌘R**. The app target builds the engine in release mode even for Swift debug builds. The first build can take several minutes.

**Product → Archive** runs the same bundling step. The archive includes the Inferrax server, the llama.cpp server and its libraries, engine version information and licenses. Model weights stay outside the app.

### Build an app and disk image

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
./build.sh --dmg
(cd dist && shasum -a 256 -c "Inferrax UI.dmg.sha256")
open "dist/Inferrax UI.app"
```

Omit `--dmg` for just the app. Set `CONFIGURATION=debug` for a Swift debug build. The script bundles both servers, their libraries, icons, license and dependency notices. It signs the helpers, libraries and app locally. The standalone app has no runtime dependency on the source tree. Use the Xcode target or the packaging script to run the complete app. A plain `swift build` compiles the Swift executable alone.

To supply a prebuilt helper, set `INFERRAX_BINARY` and `INFERRAX_NOTICES` to absolute paths to the matching Apple silicon executable and dependency notices. These can also be Xcode build settings. The app checks `/health` for `supports_sampling` and `supports_telemetry` before using those features.

### Tests

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
bash Engine/build.sh --test
```

Run `INFERRAX_TEST_HUB=1 swift test --filter inferraxHubMetadata` to compare the five catalog entries to live Hugging Face metadata without downloading weights.

The optional integration test uses an existing checkpoint. Set the model path to a complete folder on your Mac and select a free port.

```sh
INFERRAX_TEST_MODEL="$HOME/Library/Application Support/Inferrax/Models/Qwen3.5-2B-4bit" \
INFERRAX_TEST_BINARY="$PWD/dist/Inferrax UI.app/Contents/MacOS/inferrax-server" \
INFERRAX_TEST_PORT=49172 \
swift test
```

It checks server startup, automatic reconnection on launch, streaming, token counts, memory reporting, configuration mismatches, restarts and shutdown. For helpers that support telemetry, it compares the dashboard’s completed request with the streamed reply. On compatible Qwen4 and Muse Glimmer checkpoints it also checks seeded sampling, a reasoning-only reply and direct retry. When a DFlash2 draft is included, it starts the engine with that draft and verifies a streamed reply. Tests use temporary history and do not download weights.

To test Gemma image input, set `INFERRAX_GEMMA_TEST_MODEL` to the installed Gemma folder and `INFERRAX_GEMMA_TEST_BINARY` to the packaged `llama-server` executable, then run `swift test --filter gemmaImageChat`. Set `INFERRAX_GEMMA_TEST_PORT` to change the test port from 49180.

### Packaging and release

- The app icon comes from [Assets/InferraxUI.png](Assets/InferraxUI.png), a 1024 × 1024 PNG. Both build paths generate the icon sizes. The menu bar uses a monochrome [template symbol](Sources/InferraxApp/Identity.swift) that macOS tints automatically.
- Both build paths use the Xcode target’s bundle ID, `com.inferrax-ui.mac`. The standalone build uses ad hoc signing by default. For distribution, export `SIGN_IDENTITY` with your Developer ID Application identity before running `./build.sh` so the libraries, both helpers and the app use the same identity.
- Check the bundle identifier, version and minimum OS. Test installation and first launch on a clean Mac, verify the catalog and review the bundled license and third-party notices. Keep model weights out of the release.
- Notarize the signed app and staple the ticket to the app before creating the final ZIP with `ditto -c -k --keepParent "dist/Inferrax UI.app" dist/Inferrax.UI.app.zip`. Publish it as `Inferrax.UI.app.zip` so the download link above works. Include release notes and a checksum for the final ZIP. The generated `dist/` and `.build/` directories are excluded from version control.

## Credits and license

**Inferrax UI** is by **Erfan Reed**. The [Inferrax engine and original logo](https://github.com/erfanzar/inferrax) are by **Erfan Zare Chavoshi**. The app uses an adapted version of the logo. [llama.cpp](https://github.com/ggml-org/llama.cpp) powers local Gemma chat and image input.

Inferrax UI is available under the [MIT License](LICENSE). Open **About Inferrax UI → Licenses** to read the bundled license and third-party notices. Each model has its own license, available on its publisher's model page.
