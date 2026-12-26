# T4C MC – instalátor klienta

Jeden soubor, který připraví Minecraft pro server **T4C MC** (`mc.polednik.xyz`):
Minecraft 1.20.1 + Forge 47.4.28 a všechny potřebné mody.

## Jak na to

1. Stáhni **[T4C-Instalator.bat](https://github.com/polednik-xyz/t4c-mc-instalator/releases/latest/download/T4C-Instalator.bat)**.
2. Dvakrát na něj klikni. Když Windows ukáže „Systém Windows ochránil váš počítač“, klikni na **Další informace → Přesto spustit**.
3. V menu zvol **Instalovat T4C MC**, vyber volitelné mody (šipky + mezerník) a potvrď Enterem.
   Mody označené **+FPS** zrychlují hru. Nad seznamem je u každého modu česky napsané, co dělá.
   Pod seznamem vidíš náhled modu, na kterém stojíš (ikona, popis a počet stažení z Modrinthu); **M** otevře jeho stránku na Modrinthu.
4. Na konci klikni na **Spustit hru**.

Nepotřebuješ práva správce. Ovládá se šipkami, Enterem a Esc.

## Co instalátor dělá

- Najde tvou instalaci Minecraftu (oficiální launcher nebo instanci v Prism Launcheru). Jinou složku můžeš vybrat v menu.
- Když chybí Forge 47.4.28, nabídne ho stáhnout z `maven.minecraftforge.net` a nainstaluje ho. Když chybí Java 17, nabídne Eclipse Temurin 17 do `%LOCALAPPDATA%\T4C-MC\java` (když máš v uživatelském jménu diakritiku, tak do `C:\Users\Public\T4C-MC\java`).
- Když v launcheru chybí instalace s Forge, vytvoří ji (jmenuje se **T4C MC**). Před instalací tě požádá o zavření Minecraft Launcheru, jinak by ji launcher při zavření smazal.
- Stáhne mody z Modrinthu (Expandability z CurseForge), každý soubor ověří otiskem SHA-512 a uloží si je do `%LOCALAPPDATA%\T4C-MC\cache` (asi 320 MB), takže další spuštění je rychlé.
- **Nic nemaže:** původní složku `mods` přesune do `mods_backup_<datum>`.
- Přidá server **T4C MC** do seznamu serverů. Tvoje ostatní servery zůstanou.
- V oficiálním launcheru nastaví profilu Forge paměť 4–6 GB podle RAM (jen když tam žádná není).
- Všechno zapisuje do `T4C-instalator.log` vedle sebe.

## Aktualizace

Instalátor si při každém spuštění zkontroluje na GitHubu dvě věci:

- **Mody:** když se seznam modů změnil, ukáže v menu **Aktualizovat mody**. Staré verze přesune do zálohy.
- **Sebe:** když vyšla nová verze instalátoru, nabídne ti ji, ověří a spustí se znovu.

Máš verzi 1.3 nebo starší? Tu ještě aktualizovat nejde, stáhni si instalátor jednou znovu.
Mody na FPS pak zaškrtneš v menu **Přidat / odebrat volitelné mody**.

Volitelné mody můžeš později přidat nebo odebrat v menu **Přidat / odebrat volitelné mody** (položka se ukáže, až je T4C MC nainstalovaný).

## Na serveru

- Poprvé se zaregistruj: `/register <heslo> <heslo>` (aspoň 8 znaků), příště `/login <heslo>`.
- Máš originální (koupený) účet? Můžeš použít `/online`.
- Mapa světa: [map.polednik.xyz](https://map.polednik.xyz)
- Voice chat: klávesa **V** (UDP port 55017)

## Když něco nejde

Pošli soubor `T4C-instalator.log`, který je vedle instalátoru.

## Pro správce

- Seznam modů: [mody.txt](mody.txt). Jak ho změnit a proč je takový, jaký je: [docs/mody.md](docs/mody.md).
- Java, cesty s diakritikou a profil v launcheru: [docs/java-a-launcher.md](docs/java-a-launcher.md).
