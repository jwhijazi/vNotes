# Third-party notices

## Speech models

### Kokoro-82M

The default English voice is
[Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M), licensed
[Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0), run through
[Jud/kokoro-coreml](https://github.com/Jud/kokoro-coreml), also Apache 2.0.
The model is downloaded on demand and is not part of this repository.

### Phonon 40M

The French, German, Spanish, Portuguese, and Arabic voices use
[Gradium Phonon 40M](https://huggingface.co/gradium), licensed
[CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/).
**These models are for non-commercial use only.** vNotes is free and
open source; the Phonon models are downloaded separately and are not part of
the MIT-licensed source.

The app downloads Core ML bundles exported from
[`gradium/phonon-40m-multilingual`](https://huggingface.co/gradium/phonon-40m-multilingual)
and [`gradium/phonon-40m-ar`](https://huggingface.co/gradium/phonon-40m-ar)
by vNotes, using Gradium's
[`export_coreml`](https://github.com/gradium-ai/xn-ptts) at v0.8.5. The
conversion to Core ML and the curated subset of voices are changes from the
originals. The base model authors do not endorse this redistribution.
The bundles are hosted on the
[`phonon-models-v1` release](https://github.com/jwhijazi/vNotes/releases/tag/phonon-models-v1).

### Phonon voices

The voice embeddings come from
[`gradium/phonon-voices`](https://huggingface.co/gradium/phonon-voices),
licensed [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0), and are
included inside the converted bundles.

### PhononTTS runtime

The `PhononTTS` Swift package and the `xn-ptts` exporter are from
[gradium-ai/xn-ptts](https://github.com/gradium-ai/xn-ptts), licensed
MIT OR Apache 2.0.

### ZIPFoundation

Model bundles are unpacked with
[ZIPFoundation](https://github.com/weichsel/ZIPFoundation), licensed MIT.

## Provider logos

The provider marks in `Sources/vNotesKit/Assistant/Logos` come from
[SVG Logos](https://svglogos.dev/), which is built on the
[gilbarbara/logos](https://github.com/gilbarbara/logos) collection. That
collection is released under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). The
LM Studio mark was supplied directly for this project.

| File | Provider | Mark owner |
|---|---|---|
| `openai-icon.svg` | OpenAI | OpenAI |
| `anthropic-icon.svg` | Anthropic | Anthropic |
| `grok-icon.svg` | Grok | xAI |
| `deepseek-icon.svg` | DeepSeek | DeepSeek |
| `minimax-icon.svg` | MiniMax | MiniMax |
| `opencode-icon.svg` | OpenCode | OpenCode |
| `ollama.svg` | Ollama | Ollama |
| `lmstudio.svg` | LM Studio | LM Studio |

The marks are trademarks of their respective owners. vNotes uses them only to
identify compatible providers and does not claim endorsement, partnership, or
sponsorship. Custom providers use a neutral monogram.
