<div align="center">

# ⚡ cln-peer-inspect

**Local-only Lightning node fingerprinting, BOLT #9 feature bit decoder, and client diversity scanner for Core Lightning (CLN).**

[![Release](https://img.shields.io/github/v/release/PersianLightning/cln-peer-inspect?color=orange&label=version)](https://github.com/PersianLightning/cln-peer-inspect/releases)
[![Core Lightning](https://img.shields.io/badge/Core%20Lightning-CLN-f7931a)](https://github.com/ElementsProject/lightning)
[![Bash](https://img.shields.io/badge/Bash-4.0%2B-4EAA25?logo=gnubash&logoColor=white)](https://www.gnu.org/software/bash/)
[![License: MIT](https://img.shields.io/github/license/PersianLightning/cln-peer-inspect?color=blue)](LICENSE)

🌐 **Languages:** **English** | [فارسی (Persian)](README.fa.md)

</div>

---

## Overview

The Lightning Network protocol (`BOLT #1` / `BOLT #7`) intentionally omits a `User-Agent` field. **`cln-peer-inspect`** helps **Core Lightning (CLN)** node operators inspect remote nodes before opening channels or audit existing peers—entirely from local node data, without leaking pubkeys to third-party explorers.

### Key Capabilities

- 🔒 **100% Local & Private:** Queries only your own CLN node (`listnodes`, `listpeers`, `listpeerchannels`, `listchannels`). Zero external API calls.
- 🔍 **Full BOLT #9 & Fork Bit Decoder:** Decodes arbitrary-length hex feature bitfields (no 64-bit overflow) into numeric bits and human-readable names (`Req` vs. `Opt`).
- 📊 **Weighted Implementation Fingerprinting:** Estimates whether a peer runs **LND**, **CLN**, **Eclair**, or **LDK** with confidence scoring.
- ⛓️ **Chain Detection:** Identifies `option_blake2b` (bit `512`/`513`) for **BLAKE2b / XBT** nodes alongside standard **Bitcoin (SHA-256)** nodes.
- 🤝 **Graph + Local Peer Awareness:** Reports both public gossip metadata and your live connection / shared channel status—even for private, unannounced peers.
- 🌐 **Batch Client Diversity Audit:** Scans all channel peers (`--channels`) or connected peers (`--peers`) and summarizes client mix, **Splicing**, and **BOLT 12** readiness.

---

## Requirements

| Dependency | Version / Notes |
| :--- | :--- |
| **Bash** | `4.0+` (standard on Ubuntu / Debian) |
| **jq** | `sudo apt install jq` |
| **Core Lightning** | Working `lightning-cli` access |

---

## Installation

Clone the repository and make the script executable:

```bash
git clone [https://github.com/PersianLightning/cln-peer-inspect.git](https://github.com/PersianLightning/cln-peer-inspect.git)
cd cln-peer-inspect
chmod +x check-node.sh
```

**Optional — install globally** so you can run `check-node` from any directory:

```bash
sudo ln -s "$PWD/check-node.sh" /usr/local/bin/check-node
```

---

## CLI Options

| Flag / Argument | Description |
| :--- | :--- |
| `<NODE_PUBKEY>` | Analyze a single node (graph data + local peer/channel status) |
| `-v`, `--verbose` | **Single mode:** decode every active feature bit by name<br>**Batch mode:** also print each peer's pubkey and bit list |
| `-c`, `--channels` | Batch scan all peers with whom you currently have channels |
| `-p`, `--peers` | Batch scan all peers in your local peer list |
| `--cli "<cmd>"` | Custom `lightning-cli` command (e.g., custom `--lightning-dir`, `sudo`, or Docker) |
| `-h`, `--help` | Display usage information |

---

## Usage Examples

```bash
# Inspect a single node
./check-node.sh <NODE_PUBKEY>

# Inspect a node and decode every active feature bit
./check-node.sh -v <NODE_PUBKEY>

# Audit client diversity across all your channel peers
./check-node.sh --channels

# Scan all local peers with full pubkey and bit details
./check-node.sh --peers -v

# Run with a custom lightning-cli path or Docker wrapper
./check-node.sh --cli "lightning-cli --lightning-dir=/mnt/hdd/cln" --channels
```

---

## Example Output

### Single Node Analysis (`-v`)

```text
==========================================
Pubkey   : 0222d36d7b634ead665c982145f6e4507ad65c4f369902ab3ca11e379d2139dc60
Source   : Graph (listnodes) + Local Peer (listpeers)
Peer     : Connected (1 shared channel(s) | 1 normal)
Alias    : ExampleNode
Chain    : BLAKE2b / XBT (option_blake2b bit 512 - Required)
Color    : 3399ff
Delays   : 80
Features : 8000...51a1
Bits     : 0 5 7 8 12 14 17 19 23 25 27 31 35 39 44 55 63 261 267 512 515 517 2023
------------------------------------------
Decoded Bits (Req=Mandatory, Opt=Optional):
  - 0     (Req) : option_data_loss_protect
  - 31    (Opt) : option_amp [LND]
  - 63    (Opt) : option_splice
  - 512   (Req) : option_blake2b [BLAKE2b / XBT]
  - 2023  (Opt) : script_enforced_lease [LND]
------------------------------------------
Signals  :
  - LND exclusive: script_enforced_lease (bit 2022/2023)
  - LND exclusive: experimental_accountability (bit 260/261)
  - LND strong signal: AMP (bit 30/31)
  - Default LND color (#3399ff)
  - Delay 80 (LND default)
------------------------------------------
Probability:
  - LND     : 100%
------------------------------------------
Verdict  : LND (100% - High confidence)
==========================================
```

### Batch Channel Diversity Scan (`--channels`)

```text
======================================================================================
ALIAS                CLIENT  CONF  SPLICE BOLT12 DELAY   CONN   CHAIN
--------------------------------------------------------------------------------------
NodeAlpha            LND     100%  Yes    Yes    80      Yes    BLAKE2b/XBT
NodeBeta             CLN     92%   Yes    Yes    34      Yes    BLAKE2b/XBT
NodeGamma            Eclair  88%   Yes    No     144     Yes    BLAKE2b/XBT
======================================================================================
Channel Peers Scan Summary (3 unique peers | 3 connected):
  - LND     :  1 peers ( 33%)
  - CLN     :  1 peers ( 33%)
  - Eclair  :  1 peers ( 33%)
--------------------------------------------------------------------------------------
  - Splicing capable : 3/3 (100%)
  - BOLT 12 capable  : 2/3 (67%)
  - BLAKE2b / XBT    : 3/3 (100%)
======================================================================================
```

---

## Disclaimer & Limitations

> Client identification is **heuristic and probabilistic**. It relies on advertised feature bits, default node colors (e.g., `#3399ff` for LND, first 6 pubkey characters for CLN), and default `cltv_expiry_delta` values. Custom configurations, experimental forks, or manually edited metadata can reduce detection accuracy.

---

## License

Released under the [MIT License](LICENSE). Maintained by **PersianLightning**.
