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
- Oculus potřebuje Embeddium; v nabídce se zapne s ním.
- Mody jen pro server (LuckPerms, TAB, BlueMap, Chunky, spark, DirectAuth, …) do klienta nepatří.
- **Náhled volitelných modů** (ikona, popis, stažení, kategorie) se načítá živě z Modrinth API
  (`GET /v2/projects?ids=…`) na pozadí. ID projektu se bere z URL v `$ModManifest` (`cdn.modrinth.com/data/<id>/…`),
  takže pro nový volitelný mod se nic dalšího nevyplňuje. Bez internetu se náhled jen nezobrazí a instalace jede dál.
  Ikony jsou často WebP, dekóduje je WIC přes WPF (umí to Windows 10 1809+). Screenshoty z galerie se neukazují:
  má je málo modů a v konzoli by z nich byl jen barevný šum.

## Změna seznamu

1. Na serveru změň mody.
2. Pro každý nový jar zjisti URL a SHA-512 (Modrinth API `POST /v2/version_files` podle SHA-1 souboru).
3. Uprav řádek v `$ModManifest` a vydej novou verzi (GitHub Release s `T4C-Instalator.bat`).

Hráči pak jen znovu spustí instalátor; stažené mody se vezmou z mezipaměti a stáhnou se jen změněné.
