# WPA3/WPA2 Transition-Mode Downgrade — Simulation (mac80211_hwsim)

A pure **software simulation** of the transition-mode downgrade for the
cybersecurity group project. Runs on **a single** isolated Linux machine
**without any additional wireless hardware**.

> **Safety / legal:** `mac80211_hwsim` creates purely virtual radios that only
> "transmit" to each other within the same kernel. **No real RF signal** is
> emitted; no real network or device can be affected. All "attacks" target only
> your own virtual instances. Never run the injection steps against real WLAN
> interfaces.

> **Note on provenance:** These scripts were written carefully and syntax-checked,
> but could not be run on real hardware. hwsim/hostapd setups are
> version-dependent — budget some debugging time and read the logs under
> `/tmp/wpa3demo/`.

---

## What the simulation shows (and what it doesn't)

| Act | Content | In the simulation? |
|-----|---------|--------------------|
| **1 — Passive** | Beacon shows WPA2+WPA3 (AKM 2 & 8) and PMF optional (RSNE) | full |
| **2 — Attack** | Deauth -> client loses WPA3, associates over WPA2, 4-way handshake is captured | mechanism full; signal-driven roaming see below |
| **3 — Defense** | Deauth against a SAE+PMF client is ignored | PMF protection full |
| **3 — Defense** | OS downgrade caching on real devices (iPhone/Android "remembers WPA3") | NO — only with real hardware (e.g. 1x ALFA/AR9271 adapter) |
| **2 — Impact** | MITM once on WPA2: attacker sits inline, reads client's plaintext (HTTP) | full (L3 data plane via namespaces/veth, stage 7) |

**Two honest limitations:**

1. **No signal model.** Plain hwsim has no field strength / path loss. So after
   the deauth the client does not pick "the stronger" rogue AP on its own. We
   trigger the roam to the rogue deterministically (`wpa_cli roam`) to show the
   **result** (WPA2 association + handshake). The realistic, RSSI-driven variant
   is possible with **wmediumd** (Layer 2, see below).
2. **All clients are `wpa_supplicant`.** The vendor-specific downgrade caching of
   real operating systems cannot be reproduced this way — that requires real
   devices (which is your strongest Act 3 point anyway).

---

## Requirements

Debian/Ubuntu:
```bash
sudo apt install iw wireless-tools rfkill hostapd wpasupplicant \
                 aircrack-ng tshark linux-modules-extra-$(uname -r)
```
Recommended: `hostapd` and `wpa_supplicant` **>= 2.10** (stable SAE + transition mode).

---

## Procedure

```bash
sudo ./00_check.sh          # check prerequisites
sudo ./01_setup.sh          # load hwsim, 5 radios, namespaces
sudo ./02_start_aps.sh      # legitimate AP + rogue AP + captures
sudo ./03_baseline_sae.sh   # client connects via WPA3-SAE   (baseline)
sudo ./04_downgrade.sh      # deauth -> roaming -> WPA2       (downgrade)
sudo ./05_pmf_contrast.sh   # same against a SAE+PMF client   (defense)
sudo ./06_analyze.sh        # analyze RSNE/AKM + handshakes
sudo ./07_mitm.sh           # MITM on WPA2: attacker reads client traffic (impact)
sudo ./07b_mitm_teardown.sh # remove only the MITM data plane
sudo ./99_teardown.sh       # tear everything down
```

Note: the output directory may not preserve the executable bit — run
`chmod +x *.sh` once after downloading.

**Stage 7 (MITM) ordering:** stage 7 needs the client to be **on WPA2 at the
rogue**, i.e. run it directly after `04_downgrade.sh` (before `05`, which
re-hardens the client back to SAE). Typical impact run:
```bash
sudo ./03_baseline_sae.sh
sudo ./04_downgrade.sh      # client is now on WPA2 at the rogue
sudo ./07_mitm.sh           # attacker inline -> reads plaintext
sudo ./07b_mitm_teardown.sh # remove MITM data plane before continuing
```
Extra dependency: `dnsmasq` (`sudo apt install dnsmasq`); `python3` ships with
Ubuntu Server. Everything stays inside namespaces/veth — no real internet.

For recording, it helps to pause briefly between stages and show
`06_analyze.sh` alongside Wireshark on `/tmp/wpa3demo/*.pcapng`.

---

## Topology

```
              (virtual hwsim RF medium, shared kernel)
   ns_target  ----------------------------------------------  ns_client
   wtgt (AP)        Channel 1: WPA2+WPA3, PMF optional          wcli (client)
   Transition                                                    |
                                                                 | Deauth
   ns_rogue                                                   ns_attacker
   wrogue (AP)      Channel 6: WPA2 only, no PMF              wmon1 (Ch1, inject)
   Evil Twin                                                  wmon2 (Ch6, capture)
```

---

## Analysis — what to look for

- **Transition proof:** target AP beacon with AKM **2 (PSK)** *and* **8 (SAE)**,
  `mfpc=1 / mfpr=0` (PMF optional).
- **Downgrade proof:** same client MAC in the association request — before AKM **8**
  (SAE, channel 1), after AKM **2** (PSK, channel 6); auth algorithm 3 (SAE) -> 0 (Open).
- **PMF protection:** in stage 5 the client stays connected despite the deauth.
- **MITM impact (stage 7):** the capture taken *on the rogue* (`/tmp/wpa3demo/mitm_rogue.pcapng`)
  contains the client's HTTP request/response in plaintext (the demo token is
  readable). Teaching point: on WPA2 at the evil twin the attacker is inline;
  HTTPS would leak only metadata, which is why transport encryption is the
  second line of defense after the Wi-Fi layer.

---

## Layer 2 (optional): realistic signal roaming with wmediumd

If you want to show RSSI-driven roaming for real, replace the shared ideal
medium with **wmediumd** and give the rogue AP a "louder" position / better SNR.
Rough steps: install/build `wmediumd`, create a config with the hwsim MACs and
positions/SNR, run `wmediumd -c config.cfg` (instead of / in addition to the
default medium). Then the forced `wpa_cli roam` becomes unnecessary — the client
roams to the stronger rogue AP by itself. The exact config syntax depends on
your wmediumd version.

---

## Troubleshooting

- **Fewer than 5 phys / "interface missing":** old instance still up? Run
  `sudo ./99_teardown.sh`, then start again from `01`.
- **AP won't start:** `tail -n 40 /tmp/wpa3demo/hostapd_tgt.log` — usually an
  option unsupported by your hostapd version (`sae_pwe`, `sae_require_mfp`).
  Comment out the line if needed.
- **key_mgmt is PSK instead of SAE in the baseline:** hostapd too old for SAE, or
  `sae_pwe` incompatible.
- **NetworkManager interferes:** the scripts stop it; the virtual interfaces are
  isolated in namespaces anyway.
- **aireplay-ng complains about the channel:** the `-D --ignore-negative-one`
  flags are set; make sure `wmon1` is on channel 1 (`01_setup.sh`).
