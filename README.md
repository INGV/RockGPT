# 🪨 RockGPT (Containerized Version)

**RockGPT** is a self-hosted, open-source conversational assistant specialized in **geoscience knowledge**. It uses **Retrieval-Augmented Generation (RAG)** to integrate scientific content into LLM responses.  

This version is containerized with:
- [Ollama](https://ollama.com) as the inference engine
- [OpenWebUI](https://github.com/open-webui/open-webui) as the user interface

---

## 🚀 Quickstart: Add New Knowledge via RAG

### Installation

⚠️ **Important note about performance**

The use of **GPU acceleration is strongly recommended**.  
Running RockGPT with **CPU-only** may lead to **very slow inference**, high memory usage, or models **failing to load or operate correctly**, especially for large models (e.g. 32B, 70B, 72B).

For a reliable and usable experience, we highly recommend deploying RockGPT on a system equipped with **NVIDIA GPUs**.


#### 1. Prerequisites (CPU)

- Docker 19.03+
- Docker Compose v2

Verify Docker installation:

```sh
docker compose version
```

#### 1a. Prerequisites (GPU – Important)

To enable GPU acceleration (NVIDIA), your system must have:

- An NVIDIA GPU
- Recent NVIDIA drivers
- NVIDIA Container Toolkit
- Docker 19.03+
- Docker Compose v2

Verify GPU availability:
```
nvidia-smi
```

Verify Docker GPU support:
```sh
docker run --rm --gpus all nvidia/cuda:13.1.0-base-ubuntu24.04 nvidia-smi
```

If this command works, Docker can access the GPU correctly.

#### 2. Clone the repository
```sh
git clone https://github.com/INGV/RockGPT.git
cd RockGPT
```

#### 3. Get the _dataset_ for OpenWebUI and unzip it
```sh
cd openwebui/
curl -L -O "https://webservices.ingv.it/rockgpt-open-webui.zip"
unzip rockgpt-open-webui.zip
cd ..
```

#### 4. Create the configuration file

The stack is configured through a `.env` file in the repository root. Docker Compose reads it
automatically, so the deployment is fully described by the repository plus this single file, and
`docker compose up -d` is reproducible with no variables exported by hand.

```sh
cp env.example .env
chmod 600 .env
```

Then edit `.env`. Every variable is optional and falls back to the default in `compose.yml`, but
**pinning the two image tags is strongly recommended**: Open WebUI migrates its database forward on
start and cannot migrate it back, so an unintended tag change can break an existing deployment.

```sh
OLLAMA_DOCKER_TAG=0.40.22
WEBUI_DOCKER_TAG=v0.14.0-cuda
OPEN_WEBUI_PORT=8585
OLLAMA_PORT=11434
```

> ⚠️ `.env` holds the API keys and is listed in `.gitignore`. Never commit it, and never hardcode a
> key in `compose.yml`.

#### 5. Start the services

##### With GPU acceleration (recommended)

If your system has a compatible NVIDIA GPU, start the stack with:
```sh
docker compose -f compose.yml -f compose-gpu.yml up -d
```

This enables GPU usage only for the Ollama service.

##### With CPU-only

```sh
docker compose up -d
```

#### 6. Get Ollama models

**Note**: Large models (`32B` / `70B` / `72B`) are strongly recommended with GPU support.

```sh
docker compose exec ollama bash -c "ollama pull gpt-oss:20b"
docker compose exec ollama bash -c "ollama pull mixtral:8x7b"
docker compose exec ollama bash -c "ollama pull deepseek-r1:32b"
docker compose exec ollama bash -c "ollama pull gemma2:27b"
docker compose exec ollama bash -c "ollama pull llama3.3:70b-instruct-q3_K_S"
docker compose exec ollama bash -c "ollama pull orca2:13b"
docker compose exec ollama bash -c "ollama pull phi4:latest"
docker compose exec ollama bash -c "ollama pull qwen2.5:72b-instruct"
docker compose exec ollama bash -c "ollama pull qwen3.6:35b"
```

#### 7. Verify GPU offload

After loading a model, check that it runs entirely on the GPU:

```sh
docker compose exec ollama bash -c "ollama ps"
```

The `PROCESSOR` column should read `100% GPU`. A value like `40%/60% CPU/GPU` means there is not enough
VRAM: reduce the context size in Open WebUI (`num_ctx`) or use a smaller model. See the inline comments
in `compose.yml` for the KV cache settings that mitigate this.

### Configuration

All the variables below are read from `.env` (see step 4). They are optional: an empty or missing
variable falls back to the default listed here.

| Variable | Default | Description |
|---|---|---|
| `OLLAMA_DOCKER_TAG` | `0.40.22` | Ollama image tag. Pin it, and read the NVIDIA driver and upgrade notes below before changing it. |
| `WEBUI_DOCKER_TAG` | `v0.14.0-cuda` | Open WebUI image tag. Pin it: downgrades break the database. |
| `OPEN_WEBUI_PORT` | `8585` | Host port for the web interface |
| `OLLAMA_PORT` | `11434` | Host port for the Ollama API |
| `WEBUI_AUTH` | `False` | `False` skips the login prompt entirely. Set it to `True` on a networked host. |
| `WEBUI_SECRET_KEY` | *(empty)* | Session signing key. Empty means Open WebUI generates and persists one. |
| `GLOBAL_LOG_LEVEL` | `INFO` | `DEBUG`, `INFO`, `WARNING`, `ERROR`, `CRITICAL` |
| `OPENAI_API_BASE_URLS` | *(empty)* | Optional OpenAI-compatible backend alongside Ollama, comma-separated |
| `OPENAI_API_KEYS` | *(empty)* | Keys for the URLs above, in the same order, comma-separated |
| `DEFAULT_MODEL_PARAMS` | *(empty)* | Default parameters for every model, as JSON. See the note below. |
| `TASK_MODEL_EXTERNAL` | *(empty)* | Model for background tasks when the chat runs on an external backend (System Model since 0.14) |

#### Ollama and the NVIDIA driver

Every release after `0.24.0` builds its CUDA 12 backend with a toolkit that requires **NVIDIA
driver 550 or newer**, and on an older driver the failure is not graceful. Check the host with
`nvidia-smi` before raising the tag: on driver 535 stay on `0.24.0`. Measured on a host with two
Tesla V100:

| Version | Behaviour on a V100 |
|---|---|
| `0.24.0` | works on driver `535.104.05`, model fully on GPU |
| `0.30.0` – `0.30.10` | GPUs are detected, then the model load aborts with `CUDA error: device kernel image is invalid` |
| `0.30.11` and later | on driver 535 the GPUs are rejected up front with `NVIDIA driver too old, required_driver "550 or newer"`, and inference silently falls back to CPU, about 7x slower |
| `0.34.0` | works on driver `570.211.01`, verified 2026-09-11: a 26B model on one GPU, a 70B model split across both, all at 100% GPU |
| `0.40.22` | works on driver `570.211.01`, verified 2026-12-16 side by side with `0.34.0`: the same five models load with the same VRAM, all at 100% GPU, generation between -1% and +24% |

There are no `0.25` to `0.29` releases: the series goes straight from `0.24.0` to `0.30.0`.

The GPU architecture is not the constraint: compute capability 7.0 is still in the CUDA 12 preset of
the current releases (`llama/server/CMakePresets.json`, `llama_cuda_v12_linux`). Both failures come
from the same cause, the driver, and a driver update alone was enough to raise the tag. A CUDA
toolkit installed on the host is irrelevant: the image bundles its own runtime and only needs the
kernel driver.

#### Upgrading and rolling back Ollama

On a running deployment the tag comes from `OLLAMA_DOCKER_TAG` in `.env`: the default in
`compose.yml` only applies when the variable is missing. Before changing it, copy the model
manifests aside. They weigh a few kilobytes, and with the blobs untouched they are all a rollback
needs. A model that cannot be pulled again, because it was built locally with `ollama create`,
deserves a copy of its blobs too: hard links on the same filesystem cost no space.

```sh
sudo cp -a ollama/data/models/manifests ~/ollama-manifests-$(date +%Y%m%d)
sudo cp -al ollama/data/models/blobs <same-filesystem-dir>/ollama-blobs-$(date +%Y%m%d)
```

Pull the new image, set the tag in `.env`, then recreate only the `ollama` service with every compose
file the deployment was started with (the label `com.docker.compose.project.config_files` of
`docker inspect ollama` lists them):

```sh
docker pull ollama/ollama:0.40.22
docker compose -f compose.yml -f compose-gpu.yml up -d --no-deps --pull never ollama
curl -s localhost:11434/api/version
```

`--pull never` overrides `pull_policy: always`, so neither the upgrade nor a rollback depends on the
registry. Never use `docker compose restart`: it does not re-read `.env`.

Releases from 0.40 add a second manifest directory, `models/manifests-v2`. Starting 0.40 on a store
written by 0.34 left the old manifests untouched (verified on this deployment's store and on a test
store): it creates that directory empty, adds a cache under `models/metadata`, and otherwise does the
same start-up cleanup of orphan blobs as older releases. A pull, `cp` or `create` under 0.40 writes
the model's manifest to `manifests-v2` and removes the old one; only a pull also leaves a best-effort
compatibility copy that older releases can read, and a re-pull may replace the model's blobs. An `rm`
deletes the model's blobs. So until you decide to stay on the new release, pull, copy, create or
remove nothing, from the CLI, the API or the Open WebUI admin page. To roll back, stop `ollama`; if
the store changed meanwhile, restore the manifests copy and any blob missing from the snapshot; set
the old tag in `.env`, check it with `docker compose config --images`, run the same `up` command and
generate once with every model. Older releases ignore `manifests-v2` and `metadata`.

#### Upgrading and rolling back Open WebUI

Open WebUI migrates `webui.db` forward on the first start of a newer tag (0.13.5, for instance, moves
every chat's history into a table of its own) and cannot migrate it back. A rollback is therefore a
restore, so copy the data directory first, with the container stopped: a copy of a live SQLite
database can miss part of its write-ahead log.

```sh
docker compose -f compose.yml -f compose-gpu.yml stop open-webui
sudo cp -a openwebui/rockgpt-open-webui <backup-dir>/rockgpt-open-webui-$(date +%Y%m%d)
```

Then pull the new image, set `WEBUI_DOCKER_TAG` in `.env` and run the same `up -d --no-deps --pull
never` as for Ollama, naming `open-webui`; the migrations run before `/health` answers. To roll back,
stop it, put the copy back in place of the directory, set the old tag and run the same command.
Everything written after the upgrade, chats included, is lost.

#### Function calling and the task model

Open WebUI 0.11 changed the function calling default from prompt-based to **native**: the tool list
is attached to every request. Models without native tool support then fail hard — Ollama answers
`400 <model> does not support tools`, an OpenAI-compatible gateway answers `500` — and the user only
sees an empty reply. `DEFAULT_MODEL_PARAMS={"function_calling":"legacy"}` restores the prompt-based
mode, which works with every model, retrieval on a knowledge base included.

`TASK_MODEL_EXTERNAL` names the model that generates chat titles, tags and follow-up questions when
the chat itself runs on an external backend. Left empty it means "reuse the chat model", but 0.11
forwards that as an empty model id, and a gateway rejects it: the string `Model '' was not found`
ends up inside the reply. Point it at a small local model, e.g. `phi4:latest`. Since 0.14 the
setting is called System Model and the variable `SYSTEM_MODEL_EXTERNAL`; the older name is still read.

Native tool calls can vanish on 0.40 for models whose prompt Ollama renders with the Modelfile Go
template (server log: `template selection ... selected=go_template`). Measured with `qwen3:0.6b`:
15 replies in 76 came back with tokens generated but neither text nor `tool_calls` on 0.40.22, none
in 27 on 0.34.0. Upstream explains it as the model naming a tool that is not in the list, which this
path drops while llama.cpp's grammar would prevent it (ollama/ollama#19377). With
`OLLAMA_GO_TEMPLATE=false`, which moves every model without a built-in renderer to its GGUF chat
template, the same test gave 17 calls in 20 and no empty reply. In this deployment only `phi4` and
`llama3.1-70b-geogpt` take the Go template path, and neither supports tools.

> ⚠️ Both variables only **seed a fresh database**. Open WebUI stores them on first start and from
> then on the stored value wins, so changing `.env` on a running deployment has no effect. There,
> change them in the interface instead:
> - Admin Settings → Models → Model Defaults → Model Parameters → Function Calling
> - Admin Settings → Interface → Tasks → External Task Model

Check the resolved configuration before starting, to make sure `.env` is being picked up:

```sh
docker compose -f compose.yml -f compose-gpu.yml config
```

### Access the Interface
- Open your browser and go to: `http://localhost:8585`

> ℹ️ Authentication is **disabled** by default (`WEBUI_AUTH=False`): the interface opens directly on
> the preloaded admin account, with no login prompt. On a host reachable from the network this means
> anyone who can open the port has full access, including to the configured API keys.
>
> To enable authentication, set `WEBUI_AUTH=True` in `.env` and restart the stack. You can then
> sign in with the account shipped in the dataset:
> - Email: `admin@test-email.com`
> - Password: `adminpass`
>
> This password is public, and the dataset's database also holds a sign-in row without a user,
> `admin@email.com`, with the same one. Change it (Settings > Account) before anyone else can reach
> the instance: Open WebUI has no password reset flow and no SMTP support.

### Create a New Knowledge Base
- On the **left sidebar**, click the **Workspace icon**
- On the **top bar**, select the **Knowledge** tab
- Click the **"Create new knowledge base"** button (top-right)
- **Upload files** (e.g. PDF, TXT, CSV) by dragging and dropping them into the interface

> ℹ️ The system already includes a default knowledge base with 28 open-access scientific papers.

### Attach the Knowledge Base to a Model
- Navigate to: `Workspace > Models > Create New Model`
- Select a **foundational model**
- Choose the **knowledge base** you just created to bind it to the new model

### Advanced RAG Configuration
- For fine-tuning RAG settings (e.g., chunk size, embedding model, retriever strategy), refer to the [OpenWebUI documentation](https://docs.openwebui.com/)

---

## 📁 Project Structure
```
RockGPT/
├── compose.yml                     # Base stack: ollama + open-webui
├── compose-gpu.yml                 # Overlay: NVIDIA device reservation for ollama
├── env.example                     # Template for .env
├── .env                            # Local configuration, gitignored, holds the API keys
├── ollama/
│  └── data/                        # -> /root/.ollama, pulled models
├── openwebui/
│  └── rockgpt-open-webui/          # -> /app/backend/data, unpacked from the dataset zip
│     ├── webui.db                  # Users, chats, model definitions
│     ├── vector_db/                # Chroma embeddings for RAG
│     └── uploads/                  # Source documents of the knowledge base
└── README.md                       # This file
```

> ⚠️ The contents of `ollama/data/` and `openwebui/` are **not** tracked in git. After cloning, both
> directories are empty: models come from `ollama pull`, the knowledge base from the dataset zip
> (step 3).

---

## 📚 Preloaded Knowledge

The default deployment includes 28 peer-reviewed, open-access publications on:
- Seismotectonics of the Apennines
- Rock deformation and structural geology
- Regional geodynamics of Italy

---

## License & Credits
This repository is intended for academic and research purposes.  

### License
This project is licensed under the **Apache License 2.0**. See the [LICENSE](LICENSE) file for the full license text.

### Acknowledgments
RockGPT is built upon and integrates the following open-source projects:
* **[Open WebUI](https://github.com/open-webui/open-webui)** - Licensed under the BSD 3-Clause "New" or "Revised" License.
* **[Ollama](https://github.com/ollama/ollama)** - Licensed under the MIT License.

We are grateful to the maintainers and contributors of these projects for their invaluable work.


# Contribute
Thanks to your contributions!

Here is a list of users who already contributed to this repository: \
<a href="https://github.com/INGV/RockGPT/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=INGV/RockGPT" />
</a>

# Author
(c) 2025 Daniele Bailo daniele.bailo[at]ingv.it \
(c) 2025 Valentino Lauciani valentino.lauciani[at]ingv.it \
(c) 2025 Raffale Di Stefano raffaele.distefano[at]ingv.it \
(c) 2025 Fabrizio Bernardi fabrizio.bernardi[at]ingv.it 

Istituto Nazionale di Geofisica e Vulcanologia, Italia
