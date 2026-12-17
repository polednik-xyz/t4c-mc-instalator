# Java, cesty s diakritikou a profil v launcheru

## Uživatelské jméno s diakritikou (např. „Jiří“)

- **%TEMP% bývá zkrácený na 8.3** (`C:\Users\JI10BB~1\...`) a cmdlety PowerShellu 5.1 s takovou cestou padají
  („An object at the specified path … does not exist“). Instalátor proto dočasné soubory dává do
  `%LOCALAPPDATA%\T4C-MC\tmp` a pro sebe i pro Forge přepne TEMP/TMP tam.
- **Java 17 neběží ze složky s diakritikou** mimo ANSI kódovou stránku (např. „ř“ na anglických Windows):
  nenačte `java.dll` / `net.dll`. Krátká 8.3 cesta nepomůže, Java si ji sama převede zpět. Proto:
  - přenosná Java jde do `C:\Users\Public\T4C-MC\java`, když `%LOCALAPPDATA%` obsahuje diakritiku;
  - nalezená Java v cestě s diakritikou se ignoruje (Forge installer by s ní spadl).
  Složka hry s diakritikou nevadí: Forge installer běží s pracovní složkou `.minecraft` a argumentem `.`.
- **Log Forge:** vlastní `<jar>.log` si Forge u cesty s diakritikou ukládá jinam (`installer.log`). Instalátor proto Forge
  spouští přes `cmd /c … > t4c-forge.log 2>&1` a výstup přidá do `T4C-instalator.log`. Když Forge nemůže nic
  stáhnout (síť, firewall, antivirus), hráč dostane srozumitelnou hlášku místo „kód 1“.

## Instalace „T4C MC“ v oficiálním launcheru

- Když už Forge 47.4.28 ve `versions` je, Forge installer se nespouští, ale profil v `launcher_profiles.json`
  mohl zmizet. Instalátor proto po instalaci profil s `lastVersionId = 1.20.1-forge-47.4.28` doplní
  (jméno „T4C MC“, ikona Furnace); existující profily nemění, jen jim nastaví paměť, když žádnou `-Xmx` nemají.
  Před zápisem uloží zálohu `launcher_profiles.json.t4c-zaloha`.
- **Běžící launcher při zavření přepíše `launcher_profiles.json`** a nový profil smaže. Proto se před instalací
  čeká, až hráč `MinecraftLauncher.exe` zavře.
- V záložce Instalace launcheru musí být zaškrtnuté i modované verze, jinak profil s Forge není vidět.