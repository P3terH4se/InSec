# WPA3/WPA2 Transition-Mode Downgrade — Status & ToDo

> **Zweck dieser Datei:** In jeden neuen Chat hochladen. Sie sagt sofort, **wo wir
> stehen**, was schon **erledigt** ist und was **als Nächstes** dran ist. Am Ende
> jedes Chats hier abhaken / ergänzen.
>
> Ausführlicher Projekt-Kontext (Theorie, Rollen, Dramaturgie) steht separat in
> `WPA3_Transition_Mode_Downgrade_Projekt_1.md`. Diese Datei ist nur der Fortschritt.

---

## ► AKTUELLER STAND (zuerst lesen)

**Wir sind hier:** Akt 2 (Downgrade) ist **inhaltlich geschafft** — das Downgrade
von WPA3-SAE auf WPA2 wurde erfolgreich vorgeführt und der WPA2-4-Way-Handshake
liegt im pcap. Erreicht wurde das zunächst **manuell** (per BSSID-Pin), danach
wurde `04_downgrade.sh` so **repariert**, dass es das reproduzierbar als ein
Kommando macht (siehe ⚠ „04-Reparatur"). **Der reparierte `04_downgrade.sh` ist
aber noch NICHT in der VM getestet** — die neue Version muss erst per `scp`
rüber und einmal sauber durchlaufen.

**⚠ WICHTIG — Client hängt gerade noch auf dem ROGUE (WPA2), nicht auf der
SAE-Baseline.** Letzter `status`:
`bssid=02:00:00:00:01:00`, `key_mgmt=WPA2-PSK`, `wpa_state=COMPLETED`.
Das ist Folge des manuellen Downgrade-Tests. **Erster Schritt im neuen Chat:**
Baseline wiederherstellen (siehe „NÄCHSTE SCHRITTE" unten), sonst startet ein
`04`-Testlauf nicht bei SAE.

**NÄCHSTE SCHRITTE (in dieser Reihenfolge):**
1. **Reparierten `04_downgrade.sh` in die VM bringen:**
   `scp 04_downgrade.sh flix@<vm-ip>:~/wpa3demo/` (vom Mac), dann in der VM
   `chmod +x ~/wpa3demo/04_downgrade.sh`.
2. **Baseline wiederherstellen** (Client zurück auf SAE), damit der Testlauf sauber startet:
   ```
   sudo ip netns exec ns_client wpa_cli -i wcli set_network 0 bssid 00:00:00:00:00:00
   sudo ip netns exec ns_client wpa_cli -i wcli bssid_ignore clear
   sudo ip netns exec ns_client wpa_cli -i wcli reassociate
   sleep 4
   sudo ip netns exec ns_client wpa_cli -i wcli status | grep -E 'bssid|key_mgmt|wpa_state'
   ```
   Ziel: `key_mgmt=SAE`, `bssid=02:00:00:00:00:00`.
   → **Achtung:** In diesem Chat sprang der Client trotz `set_network …00:00` +
   `reassociate` NICHT von selbst zurück auf SAE (blieb auf dem Rogue). Falls das
   wieder passiert: `bssid_ignore`/Pin lösen, dann `reassociate` ggf. mehrfach, oder
   Client-Prozess neu starten (`03_baseline_sae.sh` erneut laufen lassen stellt die
   SAE-Baseline sicher wieder her).
3. **`sudo ./04_downgrade.sh`** — sollte jetzt durchlaufen und melden:
   `DOWNGRADE VOLLZOGEN: key_mgmt=WPA2-PSK am Rogue-BSSID (02:00:00:00:01:00)`.
4. Danach weiter: `sudo ./05_pmf_contrast.sh` → `sudo ./06_analyze.sh`.

**Letztes bestätigtes Ergebnis (manuell, dieser Chat):** Downgrade erfolgreich —
`bssid=02:00:00:00:01:00`, `key_mgmt=WPA2-PSK`, `wpa_state=COMPLETED`.
`tshark -r capture_ch6.pcapng -Y eapol | wc -l` = **12** EAPOL-Frames
(mehrere komplette 4-Way-Handshakes drin → genug Material fürs Video).

**BSSIDs im Labor (für Wireshark-Filter merken):**
- Ziel-AP (Transition, Kanal 1): `02:00:00:00:00:00`
- Rogue-AP (nur WPA2, Kanal 6): `02:00:00:00:01:00`
- Client-MAC: `02:00:00:00:02:00`

**Wichtige Erkenntnis aus diesem Chat (für Vortrag GOLD wert):** Der gefälschte
Deauth trennt die **aktive SAE-Verbindung NICHT** — der Ziel-AP erzwingt PMF für
SAE (`sae_require_mfp=1`), also prallen die Deauths ab (`wpa_state` bleibt
`COMPLETED`). Das „PMF optional" gilt nur für die **WPA2-Seite**, nicht für die
laufende WPA3-Verbindung. Das eigentliche Downgrade-Vehikel ist deshalb NICHT der
Deauth, sondern das **Roaming auf ein reines WPA2-BSSID**, das der duale Client
(`key_mgmt=SAE WPA-PSK`) akzeptiert. In der echten Welt triebe ein stärkeres
Rogue-Signal dieses Roaming; in der Sim (kein Signalmodell, beide APs `-30 dBm`)
wird es deterministisch per BSSID-Pin erzwungen. → Ehrliche Vortrags-Aussage:
„Deauth allein reicht gegen WPA3-SAE NICHT; der Angriff ist **zustandsabhängig**."

---

## Projekt in einem Satz

Reine Software-Simulation (`mac80211_hwsim`) des WPA3-Transition-Mode-Downgrades:
Client wird per gefälschtem Deauth von WPA3-SAE auf knackbares WPA2 heruntergestuft;
Gegenprobe zeigt, dass ein SAE+PMF-Client sich wehrt. Kein echtes Funk, alles in
einer isolierten Linux-VM.

---

## Umgebung (bereits eingerichtet)

- **Host:** MacBook Pro, Apple M1, 8 GB RAM.
- **VM:** UTM (Virtualize) → Ubuntu Server 24.04 LTS **ARM64**, Hostname `wpa3lab`,
  User `flix`, IP zuletzt `192.168.64.3` (DHCP → kann wechseln, dann `ip addr`).
- **Projektpfad in der VM:** `~/wpa3demo/` (Skripte + Configs liegen dort).
- **Zugriff vom Mac:** `ssh flix@<vm-ip>` bzw. `scp ... flix@<vm-ip>:~/wpa3demo/`.

---

## ⚠ Wichtige Entscheidungen / Stolpersteine (schon gelöst — nicht nochmal reinlaufen)

- **`aircrack-ng` fehlt auf arm64 (Ubuntu 24.04):** Das Paket wird für arm64 **nicht**
  ausgeliefert (`E: kein Installationskandidat`). Universe aktivieren hilft NICHT.
  → **Gelöst:** `aireplay-ng` wurde **aus dem Quellcode** gebaut
  (`git clone https://github.com/aircrack-ng/aircrack-ng.git` → `autoreconf -i` →
  `./configure` → `make` → `sudo make install` → `sudo ldconfig`).
  Falls die VM neu aufgesetzt wird, diesen Schritt wiederholen; die restlichen Tools
  kommen normal per `apt`.
- **`sae_pwe=2` im Client-`network={}`-Block bricht wpa_supplicant 2.10:** Der Client
  meldet beim Start `Line 15: unknown network field 'sae_pwe'` → `failed to parse
  network block` → `03_baseline_sae.sh` bricht durch `set -e` sofort ab (man landet
  ohne „Warte auf Verbindung ..." direkt wieder am Prompt). Bei wpa_supplicant ist
  `sae_pwe` eine **globale** Option, kein Netzwerk-Feld (bei hostapd dagegen gültig →
  darum lief Stage 2 problemlos).
  → **Gelöst:** Zeile aus **beiden** Client-Configs entfernt:
  `sed -i '/sae_pwe=2/d' /home/flix/wpa3demo/client_dual.conf`
  `sed -i '/sae_pwe=2/d' /home/flix/wpa3demo/client_sae.conf`
  Danach verbindet der Client sauber per SAE. (Falls `sae_pwe` gewünscht: **außerhalb**
  des `network={}`-Blocks, global oben neben `country=DE` setzen.)
  → **Achtung bei VM-Neuaufbau / frischem `scp`:** Die Original-Configs enthalten die
  Zeile wieder — Fix erneut anwenden.
- **Alle übrigen Tools** (`iw`, `rfkill`, `hostapd`, `wpasupplicant`, `tshark`,
  `linux-modules-extra-$(uname -r)`) sind auf arm64 per `apt` verfügbar.
- **Tilde `~` in der VM (dt. Layout):** `AltGr + +` bzw. rechte `⌥`-Taste am Mac,
  oder einfach `/home/flix/...` statt `~/...` schreiben.
- **`04_downgrade.sh`-Reparatur (Original-Roaming funktionierte nicht):** Das
  Original stieß das Roaming per `wpa_cli scan` + `wpa_cli roam <ROGUE>` an. Das
  **greift nicht** — der duale Client driftet unter derselben SSID zum sichereren
  SAE-BSSID zurück, das Downgrade blieb aus (`key_mgmt=SAE`, wieder am Ziel-AP).
  Zusätzlich prüfte das Original nur auf `key_mgmt=="WPA-PSK"`, wpa_cli meldet hier
  aber `WPA2-PSK` → hätte selbst bei Erfolg „nicht bestätigt" gemeldet.
  → **Gelöst:** `04_downgrade.sh` neu geschrieben. Roaming wird jetzt deterministisch
  erzwungen: Ziel-BSSID sperren (`bssid_ignore <TGT>`, Fallback `blacklist`),
  Rogue-BSSID pinnen (`set_network <id> bssid <ROGUE>`), dann `reassociate`. Warteschleife
  prüft jetzt auf `COMPLETED` **und** aktuelles BSSID == Rogue. Erfolgsprüfung matcht
  `WPA-PSK` **und** `WPA2-PSK`. Am Ende werden Pin + Sperre wieder gelöst (sauberer
  Start für Stage 5). Der irreführende Kommentar „PMF ist optional -> wirkt" wurde
  durch die korrekte Erklärung ersetzt (Deauth prallt an SAE ab).
  → **Manuell verifizierte Sequenz** (funktioniert, falls das Skript mal klemmt):
  ```
  NETID=$(sudo ip netns exec ns_client wpa_cli -i wcli list_networks | awk 'NR==2{print $1}')
  sudo ip netns exec ns_client wpa_cli -i wcli set_network $NETID bssid 02:00:00:00:01:00
  sudo ip netns exec ns_client wpa_cli -i wcli reassociate
  # status prüfen: key_mgmt=WPA2-PSK, bssid=02:00:00:00:01:00
  ```
  → **Status:** Neue Skript-Version liegt auf dem Mac (aus dem Chat geladen), muss
  noch per `scp` in die VM und einmal getestet werden. `bssid_ignore`/`blacklist`
  sperrt je nach wpa_supplicant-Version nur zeitlich begrenzt — für den einmaligen
  Demo-Lauf reicht das; bei Zurückdriften notfalls zweites reines WPA2-Client-Profil.

---

## ✅ Erledigt

- [x] UTM-VM mit Ubuntu Server 24.04 ARM64 aufgesetzt
- [x] Projektdateien per `scp` in die VM (`~/wpa3demo/`)
- [x] `chmod +x *.sh`
- [x] Abhängigkeiten installiert (Tools + Kernel-Modul-Paket)
- [x] `aireplay-ng` aus Quellcode gebaut (arm64-Workaround)
- [x] `00_check.sh` grün (hostapd/wpa_supplicant v2.10, hwsim vorhanden)
- [x] `01_setup.sh` — hwsim (5 Radios) geladen, 4 Namespaces gebaut, „Labor steht" mit 5 Interfaces
- [x] `02_start_aps.sh` — Transition-AP + Rogue-AP senden Beacons, Mitschnitte auf Kanal 1 und 6 laufen
- [x] `sae_pwe`-Stolperstein in beiden Client-Configs behoben (siehe ⚠)
- [x] `03_baseline_sae.sh` — Client per **WPA3-SAE** verbunden (`key_mgmt=SAE`, Baseline steht)
- [x] **Downgrade manuell vorgeführt** — dualer Client von SAE auf **WPA2-PSK** am
      Rogue-BSSID gebracht (`key_mgmt=WPA2-PSK`, `bssid=02:00:00:00:01:00`)
- [x] **WPA2-4-Way-Handshake im pcap bestätigt** — `capture_ch6.pcapng`, 12 EAPOL-Frames
- [x] **Erkenntnis dokumentiert:** Deauth prallt an aktiver SAE-Verbindung ab (PMF);
      Downgrade läuft übers erzwungene Roaming, nicht über den Deauth (siehe AKTUELLER STAND)
- [x] **`04_downgrade.sh` repariert** (deterministischer BSSID-Pin, korrekte Erfolgsprüfung,
      ehrliche Kommentare — siehe ⚠) — Version liegt auf dem Mac, VM-Test noch offen

---

## ☐ Simulations-Pipeline (der Reihe nach, in der VM, mit `sudo`)

- [x] `01_setup.sh` — hwsim (5 Radios) laden, 4 Namespaces bauen
- [x] `02_start_aps.sh` — legitimer Transition-AP + Rogue-AP + zwei Mitschnitte
- [x] `03_baseline_sae.sh` — Client verbindet per **WPA3-SAE** (Baseline) → `key_mgmt=SAE` ✅
- [~] `04_downgrade.sh` — Downgrade **manuell erfolgreich vorgeführt** (`key_mgmt=WPA2-PSK`
      am Rogue-BSSID, Handshake im pcap). Skript **repariert** (deterministischer
      BSSID-Pin statt `wpa_cli roam`, siehe ⚠ „04-Reparatur").
      → **OFFEN:** reparierte Version per `scp` in die VM + einmal `sudo ./04_downgrade.sh`
        testen. Erfolgskriterium: `key_mgmt=WPA2-PSK` am Rogue-BSSID (`02:00:00:00:01:00`).
      → **Vorher Baseline wiederherstellen** (Client hängt aktuell noch auf dem Rogue).
- [ ] `05_pmf_contrast.sh` — gleicher Angriff gegen **SAE+PMF-Client**
      → Erfolgskriterium: Client bleibt verbunden (gleicher BSSID) → PMF wirkt.
      → Nutzt `client_sae.conf` — `sae_pwe`-Fix dort ist bereits angewendet (s. ⚠).
- [ ] `06_analyze.sh` — RSNE/AKM aus Beacons, AKM im Assoc-Request, EAPOL, Deauths
      → liefert die Beweis-Ausgaben für Akt 1 + Akt 2.
- [ ] `99_teardown.sh` — Labor sauber abbauen (nach der Demo/Aufnahme)
- [ ] pcaps per `scp` zurück auf den Mac holen
      (`/tmp/wpa3demo/capture_ch1.pcapng`, `.../capture_ch6.pcapng`)
- [ ] In Wireshark die **2–3 Schlüssel-Frames** rausfiltern & als Screenshot/Video
      sichern: Transition-Beacon (AKM 2 **und** 8), gefälschter Deauth, WPA2-Handshake.

---

## ☐ Projekt-/Abgabe-Aufgaben (unabhängig von der Simulation)

- [ ] Gruppengröße final klären (3 oder 4 → Rollenaufteilung)
- [ ] Dragonblood-Paper (Vanhoef & Ronen) lesen, relevante CVEs notieren
- [ ] Demo-Claim + Geräteliste festlegen (was heißt „Erfolg", auf welchen Geräten)
- [ ] **Akt 3 mit echter Hardware:** Monitor-/Injection-Adapter (ALFA/AR9271) +
      echte Geräte (altes Android, aktuelles iPhone, Windows-Laptop) für den
      OS-Downgrade-Caching-Test besorgen — geht **nicht** in der Simulation.
- [ ] Demo als **Screen-Recording** aufnehmen (Desktop + Wireshark nebeneinander)
- [ ] Folien-Gliederung je Block/Person erstellen
- [ ] Rollen-/Zeitaufteilung festzurren (~3 Min pro Person)

---

## Was die Simulation abdeckt (und was nicht)

| Akt | Inhalt | In der VM-Simulation? |
|-----|--------|-----------------------|
| 1 — Passiv | Beacon zeigt WPA2+WPA3 (AKM 2 & 8), PMF optional | ✅ vollständig |
| 2 — Angriff | Deauth → WPA2-Assoziation + 4-Way-Handshake mitgeschnitten | ✅ Mechanismus (Roaming deterministisch angestoßen) |
| 3 — Verteidigung | Deauth gegen SAE+PMF-Client läuft ins Leere | ✅ vollständig |
| 3 — Verteidigung | OS-Downgrade-Caching echter Geräte (iPhone/Android) | ❌ nur mit echter Hardware |

---

## Nutzung dieser Datei

- **Am Chat-Anfang:** hochladen → Claude liest „AKTUELLER STAND" und weiß Bescheid.
- **Am Chat-Ende:** erledigte Punkte abhaken (`[ ]` → `[x]`), „AKTUELLER STAND"
  oben aktualisieren, ggf. neue Stolpersteine unter ⚠ ergänzen, Datei neu speichern.
