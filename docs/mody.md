# Seznam modů

Mody jsou v `T4C-Instalator.bat` v bloku `$ModManifest`, jeden na řádek:
`skupina|soubor|velikost|sha512|url`. Skupiny: `B` základ, `R` povinné, `O` volitelné (zaškrtnuté).

## Rozhodnutí

- **Stahuje se z Modrinthu podle pevné URL a SHA-512**, ne „nejnovější verze“. Klient musí sedět se serverem
  verzi po verzi, jinak Forge hráče vyhodí („mismatched mod channel list“).
- **Expandability 9.0.4** se stahuje z CurseForge CDN (`mediafilez.forgecdn.net`): pro Forge 1.20.1 není na
  Modrinthu a Artifacts bez něj nenastartuje.
- **JEI 15.56.0.205 bez MezzConfig.** Novější JEI (15.75) vyžaduje MezzConfig, který server nemá, a hráče to vyhodí.
- **supermartijn642configlib je povinný:** server ho má s povinným síťovým kanálem.
- Oculus potřebuje Embeddium a Colorwheel potřebuje Oculus; v nabídce se zapnou s ním.
- Mody jen pro server (LuckPerms, TAB, BlueMap, Chunky, spark, DirectAuth, …) do klienta nepatří.
- **Náhled volitelných modů** (ikona, popis, stažení, kategorie) se načítá živě z Modrinth API
  (`GET /v2/projects?ids=…`) na pozadí. ID projektu se bere z URL v `$ModManifest` (`cdn.modrinth.com/data/<id>/…`),
  takže pro nový volitelný mod se nic dalšího nevyplňuje. Bez internetu se náhled jen nezobrazí a instalace jede dál.
  Ikony jsou často WebP, dekóduje je WIC přes WPF (umí to Windows 10 1809+). Screenshoty z galerie se neukazují:
  má je málo modů a v konzoli by z nich byl jen barevný šum.

## Mody na FPS (prosinec 2026)

Podmínky: verze pro Forge 1.20.1, mod jen pro klienta (bez síťového kanálu, server o něm neví) a žádný známý
střet s Embeddiem, Oculem nebo Create. ModernFix, FerriteCore a Radium už jsou v základu.

| Mod | Co dělá | V nabídce |
|---|---|---|
| Entity Culling 1.12.3 | nekreslí moby a bloky schované za zdí | zapnutý |
| ImmediatelyFast 1.5.6 | rychlejší kreslení mobů, částic, textu a HUD | zapnutý |
| BadOptimizations 3.0.1 | nepočítá znovu světlo a barvu oblohy | zapnutý |
| Colorwheel 1.3.3 | zrychlí stroje z Create při zapnutých shaderech | **vypnutý** |

- **Colorwheel je vypnutý**, protože bez shaderů nepomáhá a má otevřená hlášení o blikání stínů
  ([#81](https://github.com/djefrey/Colorwheel/issues/81)) a o pádu na AMD 9070 XT
  ([#37](https://github.com/djefrey/Colorwheel/issues/37)). Shaderpack ho musí podporovat (Complementary od r5.7).
- **ImmediatelyFast:** jedno hlášení o pádu s alajem v kleci ze Supplementaries
  ([#552](https://github.com/RaphiMC/ImmediatelyFast/issues/552)), autor ho nezopakoval. Kdyby se to stalo, pomůže
  `"hud_batching": false` v `config/immediatelyfast.json`.

Vyřazené:

- **Flerovium:** mizí řetězy dopravníku z Create ([#72](https://github.com/MoePus/Flerovium/issues/72)).
- **Particle Core:** otevřené hlášení o výjimce při zpracování částic mimo hlavní vlákno
  ([#65](https://github.com/fzzyhmstrs/pc/issues/65)).
- **Gnetum:** rozbité ikony efektů na Forge 1.20.1 ([#134](https://github.com/decce6/Gnetum/issues/134)).
- **AsyncParticles:** autor ho sám označuje za trvalou betu kvůli konfliktům.
- **Iris Flywheel Compat:** nejde dohromady s Colorwheelem, který ho nahrazuje.
- **Dynamic FPS:** šetří výkon jen na pozadí, ve hře FPS nepřidá.

## Změna seznamu

1. Na serveru změň mody.
2. Pro každý nový jar zjisti URL a SHA-512 (Modrinth API `POST /v2/version_files` podle SHA-1 souboru).
3. U volitelného modu přidej do `$Pretty` popisek a českou větu, co dělá (pořadí v `$Pretty` = pořadí v nabídce).
4. Uprav řádek v `$ModManifest` a vydej novou verzi (GitHub Release s `T4C-Instalator.bat`).

Hráči pak jen znovu spustí instalátor; stažené mody se vezmou z mezipaměti a stáhnou se jen změněné.
