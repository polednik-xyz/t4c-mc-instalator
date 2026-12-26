# Seznam modů

Mody jsou v [`mody.txt`](../mody.txt), jeden na řádek; formát popisuje hlavička souboru. Instalátor si soubor stahuje
při každém spuštění z větve `main`, takže **změna platí pro hráče hned po mergi** a nová verze instalátoru není potřeba.

## Rozhodnutí

- **Seznam je v repu, ne v instalátoru** (od v1.4). Bez GitHubu se použije poslední uložená kopie
  (`%LOCALAPPDATA%\T4C-MC\mody.txt`). Instalátor bere jen adresy Modrinthu a CurseForge CDN a při jediném vadném
  řádku odmítne celý seznam. Kdo může mergovat do `main`, rozhoduje, co se hráčům nainstaluje.
- **Každou změnu `mody.txt` testuje GitHub Actions** (`test-modu.yml`): seznam přečte instalátor a hra se spustí se všemi
  mody a vstoupí do světa. Připojení na server test neověří.
- **Instalátor aktualizuje i sám sebe** z posledního release, se souhlasem hráče a po ověření SHA-256 z GitHubu.
- **Stahuje se z Modrinthu podle pevné URL a SHA-512**, ne „nejnovější verze“. Klient musí sedět se serverem
  verzi po verzi, jinak Forge hráče vyhodí („mismatched mod channel list“).
- **Expandability 9.0.4** se stahuje z CurseForge CDN (`mediafilez.forgecdn.net`): pro Forge 1.20.1 není na
  Modrinthu a Artifacts bez něj nenastartuje.
- **JEI 15.56.0.205 bez MezzConfig.** Novější JEI (15.75) vyžaduje MezzConfig, který server nemá, a hráče to vyhodí.
- **supermartijn642configlib je povinný:** server ho má s povinným síťovým kanálem.
- Oculus potřebuje Embeddium a Colorwheel potřebuje Oculus; v nabídce se zapnou s ním.
- Mody jen pro server (LuckPerms, TAB, BlueMap, Chunky, spark, DirectAuth, …) do klienta nepatří.
- **Náhled volitelných modů** (ikona, popis, stažení, kategorie) se načítá živě z Modrinth API
  (`GET /v2/projects?ids=…`) na pozadí. ID projektu se bere z URL v `mody.txt` (`cdn.modrinth.com/data/<id>/…`),
  takže pro nový volitelný mod se nic dalšího nevyplňuje. Bez internetu se náhled jen nezobrazí a instalace jede dál.
  Ikony jsou často WebP, dekóduje je WIC přes WPF (umí to Windows 10 1809+). Screenshoty z galerie se neukazují:
  má je málo modů a v konzoli by z nich byl jen barevný šum.

## Mody na FPS (prosinec 2026)

Podmínky: verze pro Forge 1.20.1, mod jen pro klienta (bez síťového kanálu, server o něm neví) a žádný známý
střet s Embeddiem, Oculem nebo Create (výjimka je Particle Core, viz níž). ModernFix, FerriteCore a Radium už jsou v základu.

| Mod | Co dělá | V nabídce |
|---|---|---|
| Entity Culling 1.12.3 | nekreslí moby a bloky schované za zdí | zapnutý |
| ImmediatelyFast 1.5.6 | rychlejší kreslení mobů, částic, textu a HUD | zapnutý |
| BadOptimizations 3.0.1 | nepočítá znovu světlo a barvu oblohy | zapnutý |
| Particle Core 0.3.3 | nekreslí částice, které nejsou vidět | zapnutý |
| Embeddium Extra 0.5.4.4 | další volby v nastavení grafiky, samo FPS nepřidá | zapnutý |
| Spark 1.10.53 | měří, co hru zpomaluje, samo FPS nepřidá | **vypnutý** |
| Colorwheel 1.3.3 | zrychlí stroje z Create při zapnutých shaderech | **vypnutý** |

- **Colorwheel je vypnutý**, protože bez shaderů nepomáhá a má otevřená hlášení o blikání stínů
  ([#81](https://github.com/djefrey/Colorwheel/issues/81)) a o pádu na AMD 9070 XT
  ([#37](https://github.com/djefrey/Colorwheel/issues/37)). Shaderpack ho musí podporovat (Complementary od r5.7).
- **ImmediatelyFast:** jedno hlášení o pádu s alajem v kleci ze Supplementaries
  ([#552](https://github.com/RaphiMC/ImmediatelyFast/issues/552)), autor ho nezopakoval. Kdyby se to stalo, pomůže
  `"hud_batching": false` v `config/immediatelyfast.json`.
- **Particle Core** je zapnutý na přání správce, i když má otevřené hlášení o výjimce při zpracování částic mimo hlavní
  vlákno ([#65](https://github.com/fzzyhmstrs/pc/issues/65)). Při pádech s částicemi ho zkuste odebrat jako první.

Vyřazené:

- **Flerovium:** mizí řetězy dopravníku z Create ([#72](https://github.com/MoePus/Flerovium/issues/72)).
- **Gnetum:** rozbité ikony efektů na Forge 1.20.1 ([#134](https://github.com/decce6/Gnetum/issues/134)).
- **AsyncParticles:** autor ho sám označuje za trvalou betu kvůli konfliktům.
- **Iris Flywheel Compat:** nejde dohromady s Colorwheelem, který ho nahrazuje.
- **Dynamic FPS:** šetří výkon jen na pozadí, ve hře FPS nepřidá.

## Změna seznamu

1. Na serveru změň mody.
2. Pro každý nový jar zjisti URL a SHA-512 (Modrinth API `POST /v2/version_files` podle SHA-1 souboru).
3. Uprav `mody.txt` v pull requestu a počkej, až projde **Test modů**. Po mergi hráčům instalátor nabídne **Aktualizovat mody**.

Když mod ze seznamu úplně zmizí, aktualizace ho hráčům neodebere. Pokud by kvůli němu nešli na server, ať zvolí
**Instalovat T4C MC**, to složku `mods` nahradí (stará zůstane v záloze).

## Nová verze instalátoru

Zvyš `Version` v `T4C-Instalator.bat` a vydej release se stejným tagem (`v1.4`) a souborem `T4C-Instalator.bat`.
Změna formátu `mody.txt` musí počkat, dokud nevyjde verze, která ho umí: starší by nový seznam odmítly.
