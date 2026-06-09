
# Linux Network Namespace Isolation Tool (Tor Edition)

## "Tor is NOT all you need to browse anonymously!"
### https://support.torproject.org/tor-browser/security/using-tb-safely/

An engineering solution for creating a hardware-isolated network sandbox (`network namespace`) in Linux. All L3 traffic within the isolated space is forcibly intercepted by a virtual tunnel interface (`tun2socks`) and routed exclusively through the Tor network. 

The scripts provide robust real IP leak protection (Kill Switch), `sudo` privilege dropping, secure cleaning of sensitive environment variables, and seamless XFCE4/Desktop environment integration.

---

## 🛠 Architecture & Network Flow

1. **Network Isolation:** A dedicated network namespace named `chrome` is initialized.
2. **Host-to-Namespace Link:** Traffic moves across a virtual Ethernet pair: `veth-host` \(\leftrightarrow\) `veth-chrome`.
3. **Tor Forwarding:** The local Tor SOCKS port (`9150`) and DNS port (`9053`) are bound to the namespace interface via `socat`.
4. **Tunneling:** Inside the namespace, a `tun0` interface is created. The `tun2socks` daemon routes all default traffic through the local `socat` gateway.
5. **Leak Protection:** Internal `iptables` rules strictly drop any outgoing traffic that bypasses `tun0` or the authorized `socat` loopback/inter-namespace ports. IPv6 is globally disabled inside the namespace to prevent any alternative routing leaks.

---

## 📋 System Requirements

Ensure the following packages are installed on your host system:
* `iproute2` (the `ip` command)
* `iptables`
* `socat`
* `tun2socks`
* `curl` & `jq` (used for automated Tor connectivity validation)
* `zenity` (for pushing GUI error notifications to the host desktop)
* A running **Tor** daemon on the host (SOCKS on `127.0.0.1:9150`, DNS on `127.0.0.1:9053`)

---

## 🚀 Deployment Instructions

### Step 1: Install the Scripts
Place your `start-chrome.sh` script into your local binary directory:
```bash
mkdir -p ~/.local/bin
# Copy start-chrome.sh to ~/.local/bin/start-chrome.sh
chmod +x ~/.local/bin/start-chrome.sh
```

### Step 2: Configure Passwordless sudo
To allow `start-chrome.sh` to initialize within your graphical session without constantly prompting for a password, add a rule to the `sudoers` file. 
Run `sudo visudo` and append this line to the very end:

```text
your_username ALL=(ALL) NOPASSWD:SETENV: /usr/sbin/ip netns exec chrome *, /usr/bin/sudo -E -A -u user_name *
```

### Step 3: Initialize the Network Namespace
Run the core networking script as `root`:
```bash
sudo ./setup-tor-netns.sh
```
*This setup script sets up the interfaces, registers the namespace, configures iptables, and spawns the background routing daemons.*

### Step 4: Cleanup
To tear down the network namespace, remove virtual interfaces, and kill the background `socat`/`tun2socks` workers, run:
```bash
sudo ./setup-tor-netns.sh cleanup
```

### Step 5: DNS resolv.conf
To isolate DNS requests, you can use resolv.conf in your namespace. run:
```bash
sudo cp resolv.conf /etc/netns/chrome/resolv.conf
# replace chrome with your namespace
```

---

## 🖥 XFCE4 & Desktop Integration (xdg-open / exo-open)

To ensure that actions like `xdg-open https://site.org` or opening files safely leverage your isolated script without touching global system files in `/usr/share/`, you should map them via user-level overrides. 

Follow these steps to replicate your setup:

### 1. User Application Overrides (`~/.local/share/applications/`)
Instead of modifying files inside `/usr/share/applications/` directly (which will get overwritten during system updates), copy the desktop configurations to your local profile directory and modify the `Exec` flags.

Create or edit `~/.local/share/applications/google-chrome.desktop` and `~/.local/share/applications/com.google.Chrome.desktop`. Ensure the critical `Exec` parameters are mapped as follows:

```ini
# For handling URLs and normal launches
Exec=/home/user_name/.local/bin/start-chrome.sh %U

# For standard generic launches
Exec=/home/user_name/.local/bin/start-chrome.sh

# For handling incognito flags
Exec=/home/user_name/.local/bin/start-chrome.sh --incognito
```

After creating or updating these files, reload your user desktop application database:
```bash
update-desktop-database ~/.local/share/applications/
```

### 2. XFCE4 Browser Helper Override
XFCE4 uses helper templates to manage default applications called by `exo-open`. To cleanly hook your script into XFCE's core system selection, you must update the system browser definition file.

Edit `/usr/share/xfce4/helpers/google-chrome.desktop` (requires `sudo`) and modify the `X-XFCE-Binaries` line to match your custom execution binary:

```ini
[Xfce Helper Definition]
Version=1.0
Type=X-XFCE-Helper
Name=Google Chrome
X-XFCE-Category=WebBrowser
X-XFCE-Binaries=/home/user_name/.local/bin/start-chrome.sh;
```

### 3. Setting Default Applications
Once the desktop files and helpers are in place, link them up through the XFCE GUI:
1. Open **XFCE Settings** → **Default Applications** (or `exo-preferred-applications`).
2. Under the **Web Browser** dropdown, select **Google Chrome**.
3. Now, whenever an application fires `xdg-open https://site.org` or `exo-open`, the traffic will be captured and processed safely inside your Tor network namespace.
