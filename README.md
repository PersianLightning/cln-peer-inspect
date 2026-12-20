# cln-peer-inspect

[فارسی (Persian Documentation)](README.fa.md)

A lightweight, local-only Bash tool for **Core Lightning (CLN)** operators to inspect Lightning Network nodes, decode **BOLT #9** feature bits, check local peer/channel status, detect chain extensions (including **BLAKE2b / XBT**), and estimate a node's implementation (**LND**, **CLN**, **Eclair**, **LDK**) without relying on third-party explorers.

## Features

- **100% Local & Private:** Queries only your own CLN node (`listnodes`, `listpeers`, `listpeerchannels`, `listchannels`)—no external APIs or web explorers.
- **BOLT #9 & Custom Feature Bit Decoder:** Converts arbitrary-length hex feature fields into bit numbers and human-readable names (Mandatory vs. Optional) without 64-bit integer overflow.
- **Heuristic Implementation Fingerprinting:** Estimates whether a node runs LND, CLN, Eclair, or LDK with weighted confidence percentages.
- **Chain Detection:** Identifies `option_blake2b` (bit `512`/`513`) for BLAKE2b / XBT nodes alongside standard Bitcoin (SHA-256) nodes.
- **Simultaneous Graph & Local Peer Check:** Shows both public gossip data and whether the node is currently connected or shares channels with you (works on unannounced/private peers too).
- **Batch Client Diversity Scan:** Scans all your channel peers (`--channels`) or connected peers (`--peers`) and summarizes client diversity, Splicing support, and BOLT 12 readiness.

## Requirements

- **Bash** 4.0+
- **jq** (`sudo apt install jq`)
- **Core Lightning** (`lightning-cli`)

## Installation

```bash
git clone [https://github.com/YOUR_USERNAME/cln-peer-inspect.git](https://github.com/YOUR_USERNAME/cln-peer-inspect.git)
cd cln-peer-inspect
chmod +x check-node.sh
```

Optional — install globally to run from anywhere:

```bash
sudo ln -s "$PWD/check-node.sh" /usr/local/bin/check-node
```

## Usage

```bash
# Analyze a single node by pubkey
./check-node.sh <NODE_PUBKEY>

# Decode every active feature bit by name
./check-node.sh -v <NODE_PUBKEY>

# Batch scan all peers you currently have channels with
./check-node.sh --channels

# Batch scan all peers in your local peer list (with pubkeys & bit lists)
./check-node.sh --peers -v

# Use a custom lightning-cli command (Docker, custom datadir, sudo, etc.)
./check-node.sh --cli "lightning-cli --lightning-dir=/mnt/hdd/cln" --channels

# Show help
./check-node.sh --help
```

## Example Output

### Single Node (`-v`)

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
Probability:
  - LND     : 100%
------------------------------------------
Verdict  : LND (100% - High confidence)
==========================================
```

### Batch Channel Scan (`--channels`)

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

## Disclaimer & Limitations

The Lightning Network protocol (BOLT #1 / BOLT #7) intentionally omits a `User-Agent` string. Client identification in this tool is **heuristic and probabilistic**, based on advertised feature bits, default node colors, and default CLTV expiry deltas. Custom configurations, experimental forks, or manually modified metadata can affect detection accuracy.

## License

This project is licensed under the [MIT License](LICENSE).
