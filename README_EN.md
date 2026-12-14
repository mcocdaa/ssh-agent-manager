English | [简体中文](README.md)

# SSH Agent Manager

Cross-platform SSH keypair initializer and scoped `ssh-agent` session manager for Linux, macOS, and Windows (PowerShell).

## Features

- **One-step SSH keypair generation** - Generates ed25519 keys with passphrase detection and strict permissions (`0600`/`0644` on Linux/macOS; SID-scoped `icacls` NTFS ACLs on Windows)
- **Input validation & safe key upload** - Rejects unsafe whitespace and shell metacharacters; uses `ssh-copy-id` on Linux/macOS and stdin piping on Windows (plus optional `~/.ssh/config` host alias entry in `init.ps1`)
- **Automatic Agent management** - Reuses an existing `ssh-agent` or starts a temporary one, checking key fingerprints before adding
- **Non-destructive session cleanup** - Only terminates `ssh-agent` if this session started it, and only unloads (`ssh-add -d`) a key if this session added it; pre-loaded keys survive, existing `EXIT` traps are chained, and internal Bash variables use `_SAM_` prefixes
- **Cross-platform** - POSIX/macOS-portable Bash scripts and UTF-8 (no-BOM) PowerShell scripts

## Quick Start

### 1. Initialize (First-Time Setup)

**Linux / macOS:**
```bash
./init.sh
```

**Windows (PowerShell):**
```powershell
.\init.ps1
```

Follow the prompts to enter the server address, login username, and alias. The script will:
- Generate an ed25519 keypair under `.ssh_keys/`
- Upload the public key to the remote server
- Save the active key path to `.ssh_keys/current_key`

### 2. Load Key into `ssh-agent`

**Linux / macOS:**
```bash
source setup.sh
```

**Windows (PowerShell):**
```powershell
. .\setup.ps1
```

Once loaded, you can connect within the current shell session without re-entering your passphrase:
```bash
ssh <user>@<server>
```

### 3. Exit Cleanup

- **Linux / macOS**: If `setup.sh` started a temporary `ssh-agent`, it terminates that agent via `eval "$(ssh-agent -k)"` on shell exit. If it reused an existing `ssh-agent`, it only unloads the key via `ssh-add -d` when `setup.sh` itself added it (pre-loaded keys remain loaded), and any pre-existing `EXIT` trap is chained rather than replaced.
- **Windows (PowerShell)**: On `PowerShell.Exiting`, it only unloads the key if this session added it, leaving pre-loaded keys and the system `ssh-agent` service untouched.

## Project Structure

```
.
├── init.sh / init.ps1      # Keypair creation & public key deployment
├── setup.sh / setup.ps1    # Session loader & exit cleanup hook
├── tool/
│   ├── ssh-agent.sh        # Linux/macOS core agent helper
│   └── ssh-agent.ps1       # Windows core agent helper
├── tests/
│   └── test_scripts.sh     # Mocked Bash test suite
└── .ssh_keys/              # Local key storage (gitignored)
```

## Requirements

- OpenSSH client (`ssh`, `ssh-keygen`, `ssh-agent`, `ssh-add`)
- Linux / macOS: `ssh-copy-id`, `bash`
- Windows: Built-in OpenSSH client (Windows 10/11) and PowerShell

## Verification

```bash
bash -n init.sh setup.sh tool/ssh-agent.sh tests/test_scripts.sh
bash tests/test_scripts.sh
```

## Security

See [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
