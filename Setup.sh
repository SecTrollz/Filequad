#!/usr/bin/env bash
# =============================================================================
# DFIR Toolkit Installer for macOS Monterey 12.7
# Installs: iOS/Android extraction, file system analysis, memory forensics,
#           mobile artifact parsing, network forensics, cloud/app data tools,
#           password cracking, registry analysis, remote forensics & more.
#
# Usage:
#   chmod +x install_dfir_macos.sh
#   ./install_dfir_macos.sh
#
# Run as a normal user (NOT root). The script will sudo when needed.
# Estimated time: 30–90 minutes depending on internet speed.
# =============================================================================

set -euo pipefail

# ---------- Colors & Helpers -------------------------------------------------
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

log()     { echo -e "${GREEN}[+]${RESET} $*"; }
warn()    { echo -e "${YELLOW}[!]${RESET} $*"; }
section() { echo -e "\n${CYAN}${BOLD}=== $* ===${RESET}"; }
fail()    { echo -e "${RED}[-]${RESET} $*"; }

LOGFILE="$HOME/dfir_install.log"
exec > >(tee -a "$LOGFILE") 2>&1
log "Logging all output to $LOGFILE"

# ---------- Root Check -------------------------------------------------------
if [[ $EUID -eq 0 ]]; then
  fail "Do NOT run this script as root. Run as your normal user."
  exit 1
fi

# ---------- macOS Version Check ----------------------------------------------
OS_VER=$(sw_vers -productVersion)
log "Detected macOS $OS_VER"

# ---------- Xcode Command Line Tools -----------------------------------------
section "Xcode Command Line Tools"
if ! xcode-select -p &>/dev/null; then
  log "Installing Xcode CLT..."
  xcode-select --install
  read -rp "Press Enter once the Xcode CLT installer has finished..."
else
  log "Xcode CLT already installed."
fi

# ---------- Homebrew ---------------------------------------------------------
section "Homebrew"
if ! command -v brew &>/dev/null; then
  log "Installing Homebrew..."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  # Add brew to PATH for Apple Silicon
  if [[ -f /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
    echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> "$HOME/.zprofile"
  fi
else
  log "Homebrew already installed. Updating..."
  brew update || warn "brew update had warnings (non-fatal)"
fi

# ---------- Core Dependencies ------------------------------------------------
section "Core System Dependencies"
BREW_CORE=(
  git curl wget openssl libusb libxml2 libzip cmake pkg-config
  python@3.11 python@3.12 node go rust openjdk@17
  autoconf automake libtool gettext gnu-sed coreutils
  fuse-t fuse-t-sshfs  # macOS FUSE replacement
)
for pkg in "${BREW_CORE[@]}"; do
  brew install "$pkg" 2>/dev/null || warn "Could not install $pkg (may already exist or be unavailable)"
done

# Make Python 3.11 the default pip target
PY="$(brew --prefix)/bin/python3.11"
PIP="$PY -m pip"

# ---------- iOS Device Access & Extraction -----------------------------------
section "iOS Device Access & Extraction"

# libimobiledevice suite
BREW_IOS=(
  libimobiledevice libusbmuxd ifuse ideviceinstaller usbmuxd
)
for pkg in "${BREW_IOS[@]}"; do
  brew install "$pkg" 2>/dev/null || warn "Skipping $pkg"
done

# pymobiledevice3
log "Installing pymobiledevice3..."
$PIP install --upgrade pymobiledevice3 || warn "pymobiledevice3 install issue"

# UFADE (Universal Forensic Apple Device Extractor)
log "Cloning UFADE..."
TOOLS_DIR="$HOME/dfir_tools"
mkdir -p "$TOOLS_DIR"
if [[ ! -d "$TOOLS_DIR/UFADE" ]]; then
  git clone https://github.com/proxytype/UFADE.git "$TOOLS_DIR/UFADE" || warn "UFADE clone failed"
  cd "$TOOLS_DIR/UFADE" && $PIP install -r requirements.txt 2>/dev/null || warn "UFADE deps issue"
fi

# ---------- Android Device Access & Extraction -------------------------------
section "Android Device Access & Extraction"
brew install android-platform-tools || warn "android-platform-tools issue"

# Heimdall (Samsung)
brew install heimdall || warn "heimdall issue"

# bkerler/edl (Qualcomm EDL)
log "Cloning bkerler/edl (Qualcomm EDL tool)..."
if [[ ! -d "$TOOLS_DIR/edl" ]]; then
  git clone https://github.com/bkerler/edl.git "$TOOLS_DIR/edl"
  cd "$TOOLS_DIR/edl" && $PIP install -r requirements.txt 2>/dev/null || warn "edl deps issue"
fi

# MTKClient (MediaTek)
log "Cloning MTKClient..."
if [[ ! -d "$TOOLS_DIR/mtkclient" ]]; then
  git clone https://github.com/bkerler/mtkclient.git "$TOOLS_DIR/mtkclient"
  cd "$TOOLS_DIR/mtkclient" && $PIP install -r requirements.txt 2>/dev/null || warn "mtkclient deps issue"
fi

# ---------- File System & Disk Analysis --------------------------------------
section "File System & Disk Analysis"

# The Sleuth Kit
brew install sleuthkit || warn "sleuthkit issue"

# Autopsy (Java-based GUI — download separately as no brew formula)
log "Autopsy requires manual download from https://www.autopsy.com/download/"
log "Autopsy directory placeholder created."
mkdir -p "$TOOLS_DIR/autopsy_placeholder"
cat > "$TOOLS_DIR/autopsy_placeholder/README.txt" <<'EOF'
Download Autopsy from: https://www.autopsy.com/download/
Requires Java 17 (already installed via brew install openjdk@17)
EOF

# Scalpel (file carving)
brew install scalpel 2>/dev/null || {
  warn "scalpel not in brew, building from source..."
  if [[ ! -d "$TOOLS_DIR/scalpel" ]]; then
    git clone https://github.com/sleuthkit/scalpel.git "$TOOLS_DIR/scalpel"
    cd "$TOOLS_DIR/scalpel"
    autoreconf --install
    ./configure && make && sudo make install || warn "scalpel build failed"
  fi
}

# PhotoRec / TestDisk
brew install testdisk || warn "testdisk issue"

# ewftools (Expert Witness Format)
brew install libewf || warn "libewf issue"

# Guymager — Linux only, no macOS port; note this
warn "Guymager is Linux-only. Use FTK Imager (free) or dc3dd on macOS instead."

# dc3dd
brew install dc3dd 2>/dev/null || warn "dc3dd not in brew — using dcfldd"
brew install dcfldd 2>/dev/null || warn "dcfldd not in brew either"

# ---------- Memory Forensics -------------------------------------------------
section "Memory Forensics"

# Volatility 3
log "Installing Volatility 3..."
$PIP install volatility3 || warn "volatility3 pip issue"

# Also clone for full plugin access
if [[ ! -d "$TOOLS_DIR/volatility3" ]]; then
  git clone https://github.com/volatilityfoundation/volatility3.git "$TOOLS_DIR/volatility3"
  cd "$TOOLS_DIR/volatility3" && $PIP install -r requirements.txt || warn "vol3 deps issue"
fi

# LiME — kernel module, Linux/Android only
warn "LiME is a Linux kernel module (Android RAM capture). Not applicable on macOS."

# ---------- Mobile Artifact Parsing ------------------------------------------
section "Mobile Artifact Parsing"

# ALEAPP
if [[ ! -d "$TOOLS_DIR/ALEAPP" ]]; then
  git clone https://github.com/abrignoni/ALEAPP.git "$TOOLS_DIR/ALEAPP"
  cd "$TOOLS_DIR/ALEAPP" && $PIP install -r requirements.txt 2>/dev/null || warn "ALEAPP deps issue"
fi

# ILEAPP
if [[ ! -d "$TOOLS_DIR/iLEAPP" ]]; then
  git clone https://github.com/abrignoni/iLEAPP.git "$TOOLS_DIR/iLEAPP"
  cd "$TOOLS_DIR/iLEAPP" && $PIP install -r requirements.txt 2>/dev/null || warn "iLEAPP deps issue"
fi

# APOLLO
if [[ ! -d "$TOOLS_DIR/APOLLO" ]]; then
  git clone https://github.com/mac4n6/APOLLO.git "$TOOLS_DIR/APOLLO"
  cd "$TOOLS_DIR/APOLLO" && $PIP install -r requirements.txt 2>/dev/null || warn "APOLLO deps issue"
fi

# VLEAPP
if [[ ! -d "$TOOLS_DIR/VLEAPP" ]]; then
  git clone https://github.com/abrignoni/VLEAPP.git "$TOOLS_DIR/VLEAPP"
  cd "$TOOLS_DIR/VLEAPP" && $PIP install -r requirements.txt 2>/dev/null || warn "VLEAPP deps issue"
fi

# MVT (Mobile Verification Toolkit — also parses iOS/Android artifacts)
log "Installing MVT..."
$PIP install mvt || warn "mvt pip issue"

# ---------- Timeline & Log Analysis ------------------------------------------
section "Timeline & Log Analysis"

# Plaso / log2timeline
$PIP install plaso 2>/dev/null || {
  warn "plaso direct install failed, trying via pipx..."
  $PIP install pipx 2>/dev/null
  pipx install plaso 2>/dev/null || warn "plaso unavailable — try: pip3 install plaso in a virtualenv"
}

# Timesketch (server component — Docker recommended)
log "Timesketch is best run via Docker on macOS."
brew install docker 2>/dev/null || warn "docker brew issue"
cat > "$TOOLS_DIR/start_timesketch.sh" <<'EOF'
#!/bin/bash
# Start Timesketch via Docker
curl -s https://raw.githubusercontent.com/google/timesketch/master/docker/release/docker-compose.yml -o timesketch-docker-compose.yml
docker-compose -f timesketch-docker-compose.yml up -d
echo "Timesketch available at http://localhost:5000"
EOF
chmod +x "$TOOLS_DIR/start_timesketch.sh"

# ---------- Network Forensics ------------------------------------------------
section "Network Forensics"
brew install wireshark 2>/dev/null || warn "wireshark brew issue"
brew install tcpdump nmap || warn "tcpdump/nmap issue"

# NetworkMiner — Windows/.NET app; run via Mono on macOS
brew install mono 2>/dev/null || warn "mono issue"
log "Download NetworkMiner from https://www.netresec.com/?page=NetworkMiner and run with: mono NetworkMiner.exe"

# PiRogue Tool Suite
if [[ ! -d "$TOOLS_DIR/pirogue-tool-suite" ]]; then
  git clone https://github.com/PiRogueToolSuite/pirogue-cli.git "$TOOLS_DIR/pirogue-tool-suite" 2>/dev/null || warn "PiRogue clone failed"
fi
$PIP install pirogue-cli 2>/dev/null || warn "pirogue-cli pip issue"

# ---------- File Metadata & Identification -----------------------------------
section "File Metadata & Identification"
brew install exiftool libmagic hashdeep || warn "metadata tools issue"
$PIP install python-magic || warn "python-magic issue"

# md5deep is part of hashdeep
log "md5deep included in hashdeep package."

# ---------- Database Analysis ------------------------------------------------
section "Database Analysis"
brew install sqlite || warn "sqlite issue"
brew install db-browser-for-sqlite 2>/dev/null || {
  brew install --cask db-browser-for-sqlite || warn "DB Browser for SQLite issue"
}
$PIP install sqlparse || warn "sqlparse issue"

# Hindsight (Chrome artifact parser)
if [[ ! -d "$TOOLS_DIR/hindsight" ]]; then
  git clone https://github.com/obsidianforensics/hindsight.git "$TOOLS_DIR/hindsight"
  cd "$TOOLS_DIR/hindsight" && $PIP install -r requirements.txt 2>/dev/null || warn "hindsight deps issue"
fi

# ---------- Password & Encryption --------------------------------------------
section "Password & Encryption Tools"

# Hashcat
brew install hashcat || warn "hashcat issue"

# John the Ripper
brew install john-jumbo 2>/dev/null || brew install john || warn "John the Ripper issue"

# OpenSSL already installed above

# VeraCrypt
brew install --cask veracrypt 2>/dev/null || warn "VeraCrypt cask issue"

# ---------- Registry & Windows Artifacts -------------------------------------
section "Registry & Windows Artifact Parsers"

# python-registry tools
$PIP install python-registry regipy || warn "registry parser pip issue"

# RegRippy
if [[ ! -d "$TOOLS_DIR/regripper" ]]; then
  warn "RegRippy is Perl-based. Installing Perl deps..."
  brew install perl || warn "perl issue"
  git clone https://github.com/keydet89/RegRipper3.0.git "$TOOLS_DIR/regripper" 2>/dev/null || warn "RegRipper clone failed"
fi

# python-evtx (Windows event log parser)
$PIP install python-evtx || warn "python-evtx issue"

# ParseUSBs
if [[ ! -d "$TOOLS_DIR/ParseUSBs" ]]; then
  git clone https://github.com/woanware/ParseUSBs.git "$TOOLS_DIR/ParseUSBs" 2>/dev/null || warn "ParseUSBs clone failed"
fi

# ---------- Remote & Enterprise Forensics ------------------------------------
section "Remote & Enterprise Forensics"

# Velociraptor
log "Downloading latest Velociraptor binary for macOS..."
VR_URL=$(curl -s https://api.github.com/repos/Velocidex/velociraptor/releases/latest \
  | grep "browser_download_url.*darwin.*amd64" | head -1 | cut -d '"' -f 4)
if [[ -n "$VR_URL" ]]; then
  curl -L "$VR_URL" -o "$TOOLS_DIR/velociraptor" && chmod +x "$TOOLS_DIR/velociraptor"
  log "Velociraptor installed to $TOOLS_DIR/velociraptor"
else
  warn "Could not auto-detect Velociraptor download URL. Get it from https://github.com/Velocidex/velociraptor/releases"
fi

# GRR — server-side, Docker recommended
log "GRR Rapid Response is best run as a server. See https://grr-doc.readthedocs.io"

# Turbinia — Google Cloud-based, Python client installable
$PIP install turbinia 2>/dev/null || warn "turbinia pip issue"

# IPED (Brazilian Federal Police evidence processor — Java)
log "IPED requires manual download. Get the latest release from:"
log "https://github.com/sepinf-inc/IPED/releases"
mkdir -p "$TOOLS_DIR/iped_placeholder"
cat > "$TOOLS_DIR/iped_placeholder/README.txt" <<'EOF'
Download IPED from: https://github.com/sepinf-inc/IPED/releases
Requires Java 17 (already installed). Run with: java -jar iped.jar
EOF

# ---------- Python DFIR Ecosystem --------------------------------------------
section "Python DFIR Libraries & Utilities"
$PIP install \
  pyewf pytsk3 \
  construct \
  pycryptodome \
  yara-python \
  pefile \
  oletools \
  xlrd openpyxl \
  requests httpx \
  dissect \
  dfvfs \
  artifacts \
  velociraptor-api-client 2>/dev/null || warn "Some Python packages had issues (non-fatal)"

# ---------- Frameworks & DFIR Distro Tools -----------------------------------
section "Forensic Framework Tools"

# SIFT Workstation tools (selected cross-platform components)
log "Pulling key SIFT-equivalent brew tools..."
SIFT_TOOLS=(
  binwalk foremost bulk_extractor xxd hexedit
)
for t in "${SIFT_TOOLS[@]}"; do
  brew install "$t" 2>/dev/null || warn "Could not install $t"
done

# binwalk Python deps
$PIP install binwalk 2>/dev/null || warn "binwalk pip issue"

# Apache Tika
log "Installing Apache Tika server..."
TIKA_JAR="$TOOLS_DIR/tika-server.jar"
TIKA_URL="https://dlcdn.apache.org/tika/3.0.0/tika-server-standard-3.0.0.jar"
if [[ ! -f "$TIKA_JAR" ]]; then
  curl -L "$TIKA_URL" -o "$TIKA_JAR" || warn "Tika download failed"
fi
cat > "$TOOLS_DIR/start_tika.sh" <<'EOF'
#!/bin/bash
java -jar ~/dfir_tools/tika-server.jar --host=localhost --port=9998
EOF
chmod +x "$TOOLS_DIR/start_tika.sh"

# ---------- Reporting --------------------------------------------------------
section "Reporting & Utilities"

brew install pandoc wkhtmltopdf 2>/dev/null || warn "pandoc/wkhtmltopdf issue"
$PIP install \
  jinja2 \
  reportlab \
  weasyprint 2>/dev/null || warn "reporting pip packages issue"

# ---------- Create Launcher Scripts ------------------------------------------
section "Creating Launcher Helper Scripts"

cat > "$TOOLS_DIR/run_aleapp.sh" <<'EOF'
#!/bin/bash
python3.11 ~/dfir_tools/ALEAPP/aleapp.py "$@"
EOF

cat > "$TOOLS_DIR/run_ileapp.sh" <<'EOF'
#!/bin/bash
python3.11 ~/dfir_tools/iLEAPP/ileapp.py "$@"
EOF

cat > "$TOOLS_DIR/run_apollo.sh" <<'EOF'
#!/bin/bash
python3.11 ~/dfir_tools/APOLLO/apollo.py "$@"
EOF

cat > "$TOOLS_DIR/run_vol3.sh" <<'EOF'
#!/bin/bash
python3.11 ~/dfir_tools/volatility3/vol.py "$@"
EOF

cat > "$TOOLS_DIR/run_hindsight.sh" <<'EOF'
#!/bin/bash
python3.11 ~/dfir_tools/hindsight/hindsight.py "$@"
EOF

chmod +x "$TOOLS_DIR"/*.sh

# ---------- PATH Additions ---------------------------------------------------
section "Updating PATH"

SHELL_RC="$HOME/.zshrc"
[[ $SHELL == */bash ]] && SHELL_RC="$HOME/.bash_profile"

cat >> "$SHELL_RC" <<'PATHBLOCK'

# ---- DFIR Toolkit PATH ----
export DFIR_TOOLS="$HOME/dfir_tools"
export PATH="$DFIR_TOOLS:$PATH"
# Homebrew Python 3.11
export PATH="$(brew --prefix)/opt/python@3.11/bin:$PATH"
# Java (for Autopsy, IPED, Tika)
export PATH="$(brew --prefix)/opt/openjdk@17/bin:$PATH"
export JAVA_HOME="$(brew --prefix)/opt/openjdk@17"
PATHBLOCK

log "PATH updated in $SHELL_RC"

# ---------- Summary ----------------------------------------------------------
section "Installation Complete!"

echo ""
echo -e "${BOLD}All tools installed to:${RESET} $TOOLS_DIR"
echo -e "${BOLD}Install log saved to:${RESET}  $LOGFILE"
echo ""
echo -e "${BOLD}Installed Tool Locations:${RESET}"
echo "  iOS Extraction     : brew (libimobiledevice), $TOOLS_DIR/UFADE"
echo "  Android            : brew (adb/fastboot/heimdall), $TOOLS_DIR/edl, $TOOLS_DIR/mtkclient"
echo "  Disk Forensics     : brew (sleuthkit/testdisk), Autopsy → manual install"
echo "  Memory Forensics   : vol3 (pip + $TOOLS_DIR/volatility3)"
echo "  Mobile Artifacts   : $TOOLS_DIR/{ALEAPP,iLEAPP,APOLLO,VLEAPP}"
echo "  MVT                : mvt-ios / mvt-android (pip, in PATH)"
echo "  Timeline           : plaso/log2timeline (pip), Timesketch → $TOOLS_DIR/start_timesketch.sh"
echo "  Network            : wireshark, tcpdump, nmap (brew), NetworkMiner → manual"
echo "  Passwords          : hashcat, john (brew)"
echo "  Registry/EVTX      : regipy, python-evtx (pip), $TOOLS_DIR/regripper"
echo "  Remote Forensics   : $TOOLS_DIR/velociraptor, Turbinia (pip)"
echo "  IPED               : Manual download → $TOOLS_DIR/iped_placeholder/README.txt"
echo "  Tika               : $TOOLS_DIR/tika-server.jar → run via start_tika.sh"
echo "  DB Browser         : brew cask (GUI app in Applications)"
echo "  Hindsight          : $TOOLS_DIR/hindsight"
echo ""
echo -e "${YELLOW}Manual steps still needed:${RESET}"
echo "  1. Autopsy         → https://www.autopsy.com/download/"
echo "  2. IPED            → https://github.com/sepinf-inc/IPED/releases"
echo "  3. NetworkMiner    → https://www.netresec.com/?page=NetworkMiner"
echo "  4. FTK Imager      → https://www.exterro.com/digital-forensics-software/ftk-imager"
echo ""
echo -e "${GREEN}Run: source $SHELL_RC  (or restart terminal) to activate new PATH${RESET}"
echo ""
