# Historie změn - Sentinel Client (Android)

## 2026.12.006

**Shrnutí:** Aplikace se zase dá sestavit, vypadá jako Sentinel a má přehledy bezpečnosti jen pro čtení.

- **Opraveno: aplikaci nešlo sestavit.** 2026.12.005 přidala `flutter_secure_storage` vedle `package_info_plus ^10.1`, což `pub` nevyřeší (každý chce jiný `win32`), a dva widgety volaly `tr` bez importu. `package_info_plus` je nově `^9.0.1`, import je doplněn a `flutter analyze` nehlásí žádnou chybu ani varování.
- **Motivy:** stejné předvolby jako ve webu Sentinelu a v Alertu — auto (podle systému), tmavý, světlý, midnight, terminal, sepia, vysoký kontrast — v Nastavení; volba se ukládá i k účtu (`/api/user/theme`). Obrazovky berou barvy z jedné palety (`lib/theme/app_theme.dart`) místo 450 dvojic tmavá/světlá.
- **Nové obrazovky** (Více → Bezpečnost): Zranitelnosti, Security Center, Aegis sondy. Jen pro čtení; neúspěšný požadavek řekne důvod místo prázdného seznamu.
- **Z repozitáře odstraněn hotový APK.** `release/sentinel_client-latest.apk` (květen 2026, 52 MB) obsahoval starý výchozí klíč `sentinel_secret_token_2026`, adresu v domácí síti autora, e-mail a cestu sestavení. Aplikaci si sestavte sami.
- Testy: `test/strings_test.dart` (každý text v obou jazycích, každý klíč použitý obrazovkou existuje, shodné zástupné znaky).
- Neověřeno na zařízení: rozvržení obrazovek s novými motivy (kontrola byla `flutter analyze`, `flutter test` a ladicí sestavení).

## 2026.12.005

**Souhrn:** Heslo a API klíč se ukládají do úložiště klíčů platformy (flutter_secure_storage: Android Keystore, iOS Keychain) místo nešifrovaných SharedPreferences, odkud šly přečíst ze zálohy nebo z rootnutého zařízení. Hodnoty uložené staršími verzemi se při prvním spuštění přesunou a ze starého místa smažou; odhlášení uložené heslo vymaže. Služba na pozadí je čte ze stejného místa.

## 2026.12.004

**Souhrn:** Zbývající texty napsané přímo v kódu jdou přes překladovou tabulku, takže celá aplikace se řídí nastavením čeština/angličtina: nápovědy, tooltipy, prázdné stavy, počty, dialogy, snackbary, chyby chatu a spojení i notifikace na pozadí (služba na pozadí čte jazyk z uloženého nastavení). Doplněny klíče, které obrazovky používaly, ale tabulka je neměla — na těch místech se dosud zobrazoval surový klíč.

## 2026.06.022

**Souhrn:** Srovnání verze se serverem Sentinel v2026.06.022, funkční shoda s webem (40+ obrazovek), přepracovaná stabilita spojení (LLDAP + automaticky založený API klíč) a kompletní živý audit všech 138 API endpointů proti běžícímu serveru.

### Spojení a přihlášení

* **Automaticky založený API klíč (rychlé ověření):** Po prvním úspěšném přihlášení přes LLDAP klient jednou zavolá `POST /api/apikeys` a uloží vrácený token (`login_gate._provisionApiKey` + `SentinelProvider._ensureApiKey`). Každý další požadavek se ověřuje okamžitým vyhledáním `X-API-Key` v DB místo LDAP bindu na každý požadavek, což odstranilo několikasekundovou latenci, kvůli které spojení kmitalo „online/offline". Klíč se zakládá se `scope: admin`; kdo není superadmin, automaticky zůstává u LLDAP.
* **Samooprava neplatného klíče:** Na neplatný uložený klíč server odpoví `302 → /login` (HTTP klient přesměrování následuje na HTML stránku). `_markFailure` tento případ pozná (`FormatException`/`401`) a klíč zahodí, takže další požadavek se ověří přes LLDAP a klíč se založí znovu — zotavení do dvou cyklů dotazování. Přihlášení už nepředvyplňuje ani neposílá možná neplatný klíč a ověřuje, že odpověď `status_check` je opravdu JSON, aby přesměrování nevypadalo jako úspěch.
* **Konec samovolného odhlašování a kmitání:** `refreshIssues`/`refreshMetrics` sloučeny do jediného hlídaného `_refreshAll()` (žádné překrývající se dotazy zatěžující LDAP); stav se přepne na OFFLINE až po dvou selháních za sebou a při úspěchu se hned vrátí. Timeouty zvýšeny z 10 s na 30 s. Krátký výpadek už uživatele nevrátí na přihlašovací obrazovku.
* **Jedna instance provideru a socketu:** `ChangeNotifierProxyProvider.update` používá existující provider, místo aby ho (i s WebSocketem) při každé změně nastavení zakládal znovu.

### Opravy UI

* **Líné načítání záložek:** `main.dart` už nestaví všech deset obrazovek najednou (každá se svým dotazem). Obrazovky se inicializují až při první návštěvě, takže při startu nevzniká lavina ~15–20 souběžných požadavků.
* **Kolize Hero tagů:** Všech devět `FloatingActionButton` dostalo vlastní `heroTag` — opraven pád „multiple heroes share the same tag" při přechodu mezi obrazovkami.
* **Přetékající řada akcí:** Víc než 15 tlačítek v záhlaví detailu incidentu se posouvá vodorovně místo přetečení o ~491 px.
* **Přetékající titulky:** 49 titulků obrazovek je v `Flexible` + `TextOverflow.ellipsis`, takže dlouhé české titulky už nepřetékají vedle tlačítek.

### Správnost dat a API (ověřeno živě proti serveru v2026.06.024)

* **Přehled:** nejčastější pluginy čtou `plugin`/`total` (dřív `plugin_name`/`count` → zobrazovalo `?`); poslední incidenty čtou `channel` (dřív `channel_type` → prázdný odznak).
* **Historie metrik:** `/api/metrics/history` na serveru neexistuje; `fetchMetricHistory` odvozuje historii metriky z `/api/predictions`.
* **Obrazovka pluginů:** čipy statistik přemapovány na skutečná pole `today`/`resolved_30d`/`active` (dřív neexistující `triggered`/`matched`/`errors`).
* **Soubory KB:** používá předformátované `size_str` ze serveru; nesmyslný popisek „? chunks" se skryje, když server počet neposílá.
* **Opravená těla POST (server vracel 400 a nic neuložil):** šablony komentářů posílají `name` (dřív `title`); vlastní vzory posílají `{name, plugin, pattern, channel}` (dřív `plugin_name` bez `name`) a dialog přidání dostal povinné pole *Název*. Obojí ověřeno živě (HTTP 200).
* **Kompletní audit endpointů:** všech 138 volání `/api/*` vyzkoušeno proti živému serveru — každý GET i endpoint s parametrem v cestě vrací 200, všechna těla POST/PUT odpovídají polím, která server čeká, a u všech obrazovek se seznamy (relace, auditní stopa, changelog, topologie, agenti, zdraví, historie incidentů, falešné poplachy, pravidla potlačení a odložení, wiki, fronta, …) ověřeno čtení správných klíčů.

## 2026.05.008

**Souhrn:** Signál přítomnosti na pozadí, automatické dotazování telemetrie, vizuální offline režim a jednotné verzování aplikace.

### Funkce a vylepšení

* **Trvalá přítomnost na pozadí (`ping_presence`):** Mechanismus signálu přes WebSocket mezi backendem Flask (`chat_service.py`) a izolovaným vláknem aplikace (`background_service.dart`). Služba na pozadí posílá signál přítomnosti každých 60 s, takže spící relace na pozadí neodstraní hlídač nečinnosti serveru (120 s).
* **Automatické dotazování na popředí:** Časovač v `SentinelProvider` obnovuje incidenty a metriky serveru každých 10 s, dokud je aplikace na popředí — není nutné stále obnovovat ručně.
* **Vizuální offline režim:** `dashboard_screen.dart` dostal reaktivní chybový stav. Když `provider.isOnline` klesne na false, na celý přehled se okamžitě použije šedý filtr s výrazným červeným pruhem (`SPOJENÍ ZTRACENO - OFFLINE`).
* **Jednotné verzování:** Rozeseté natvrdo zapsané verze nahradila knihovna `package_info_plus` ve `storage_service.dart`. Aplikace čte verzi jen z `pubspec.yaml` za běhu a přes jeden getter ji zobrazuje v horní liště i v nastavení.

### Opravy a úpravy kódu

* **Tiché polykání výjimek HTTP:** Z `api_service.dart` odstraněny staré bloky `try-catch`, které skrývaly výpadky sítě. Hlavní REST endpointy mají striktní timeout 10 s, takže selhání se projeví a okamžitě přepne globální stav online.
* **Obnova dat při přepnutí záložky:** Vyřešeno zastarávání dat kvůli `IndexedStack`, které obrazovky drží naživu. Spodní navigace v `main.dart` při klepnutí na záložku vynutí okamžitou obnovu dat.

## 2026.05.007

**Souhrn:** Přímý chat P2P v reálném čase, služba na pozadí 24/7 pro Android, dynamické motivy UI a směrování podle ID zařízení.

### Funkce a vylepšení

* **Přímý chat admin–klient:** Zasílání zpráv v reálném čase přes soukromé místnosti Flask-SocketIO. Administrátor může z tabulky aktivních klientů začít přímou, nestálou konverzaci (bez historie na serveru) s jakýmkoli připojeným klientem (web i mobil).
* **Služba na pozadí 24/7:** `flutter_background_service` nasazuje trvalou službu Androidu na popředí. Aplikace drží WebSocket spojení, takže kritická upozornění a přímé zprávy chodí jako push notifikace i se zavřenou aplikací nebo zamčenou obrazovkou.
* **Směrování podle ID zařízení (UUID):** Sledování spojení na serveru i v klientu používá trvalé `device_id` místo IP adres. Zprávy tak správně dojdou i na telefony, které střídají sítě (Wi-Fi/LTE), a nevzniká ozvěna na více zařízeních přihlášených pod stejným uživatelem.
* **Motivy (světlý/tmavý):** Mobilní UI přepíná světlý a tmavý režim za běhu. Natvrdo zapsané barvy (`0xff161616`, `Colors.white`) na všech obrazovkách nahradily vazby na `Theme.of(context)` řízené `StorageService`.
* **Vypínač služby na pozadí:** V nastavení lze službu na pozadí zapnout nebo pozastavit — volba mezi spotřebou baterie a dostupností v reálném čase.
* **Ikona chatu u klientů:** Tabulky klientů ve webu (`script.js`) i v aplikaci (`info_screen.dart`) mají u aktivních klientů ikonu chatu, která se skryje u zařízení, na kterém uživatel právě je (aby si nepsal sám se sebou).

### Opravy a úpravy kódu

* **Pád životního cyklu provideru:** Opravena výjimka `SentinelProvider was used after being disposed`. Načítání `refreshIssues` a `refreshMetrics` odděleno od biometrického automatického přihlášení, takže aplikace nepadá, když se `LoginGate` při rychlé navigaci zruší.
* **Migrace knihovny notifikací:** `flutter_local_notifications` upraveno na nekompatibilní změny syntaxe `v21.0.0` (pojmenované parametry `channelId`, `channelName` místo pozičních).
* **Chyby kompilace konstantních dekorací:** Opraveny chyby `Invalid constant value` a `Color can't be assigned to BorderSide` způsobené `const` u vlastností závislých na motivu.
* **Hlavičky LDAP/API:** Aplikace všude posílá novou hlavičku `X-Device-ID` spolu s `X-Client-User` a záložním Basic Auth, takže při navazování socketu na pozadí nevznikají smyčky 401.

---

## 2026.05.006

**Souhrn:** První nativní aplikace pro Android, rozšíření API pro mobil a bezpečnější přihlašování.

### Funkce a vylepšení

* **Sentinel Client (Android):** První oficiální nativní aplikace (`sentinel-app`) postavená ve Flutteru — plně funkční řídicí centrum Sentinelu optimalizované pro mobil, s moderním tmavým vzhledem.
* **Biometrické přihlášení (`local_auth`):** Ověření otiskem prstu nebo obličejem. Aplikace bezpečně uloží přihlašovací údaje a pro přístup bez hesla vyžaduje úspěšné biometrické ověření.
* **Ověření API klíčem (`X-API-Key`):** Backend (`chat_service.py`) podporuje ověření klíčem v hlavičce určené pro externí klienty a agenty, takže se nemusí s každým požadavkem posílat heslo přes Basic Auth.
* **Rozlišení klientů v přehledu spojení:** Sledování spojení rozlišuje uživatele webu a aplikace; mobilní klienti mají v seznamu připojených příponu `(Mobil)`.
* **Nativní JSON endpoint (`/api/v1/issues`):** Rychlý endpoint bez HTML vrstvy vrací surová data incidentů ze SQLite (včetně dvojího pojmenování `channel_type` a `channelType`) pro spolehlivé parsování v typových modelech aplikace (`IssueModel.fromJson`).
* **Telemetrie v reálném čase:** Widgety (`SysMonitorWidget`) zrcadlí stavové odznaky webu — barevné závažnosti, počet aktivních klientů, latence AI a délka fronty, vše se obnovuje samo.
* **Interaktivní matice incidentů:** Klepnutí na stavový odznak (`LOGS`, `AGENTS`, `ROOT`, `SECURITY`) otevře `IssueDetailsScreen` s rozparsovanými logy a tlačítky pro AI Autofix, sdílení, ignorování a mazání přímo z telefonu.
* **Nativní push notifikace:** Systémové notifikace Androidu (`flutter_local_notifications`) pro upozornění z jádra Sentinelu, s vypínačem a testem v nastavení.
* **Přepracovaný AI chat:** Rozhraní chatu zvládá surové výstupy modelu — vlastní parser (`_cleanHtml`) odstraní formátovací značky (`<b>`, `<br>`) a odpovědi se zobrazují v čitelných bublinách s odlišeným vzhledem uživatele a démona Sentinelu.

### Opravy a úpravy kódu

* **Přetékání zobrazení:** Vyřešeny výjimky vykreslování (`Vertical viewport was given unbounded height` a vodorovné přetečení `AppBar`) náhradou vnořených `ListView` za `CustomScrollView` (`SliverFillRemaining`), `Expanded` a `FittedBox` — stabilní vzhled na všech velikostech displeje.
* **Zachování obrazovek při přepínání:** Navigace přešla na `IndexedStack`, takže se obrazovky při přepnutí záložky nestaví znovu a přehledy i historie chatu zůstávají živé.
* **Záložní Basic Auth:** `api_service.dart` posílá vedle API klíče i Basic Auth jako zálohu, aby při nesouladu klíče nevznikaly tiché výpadky 401.
* **Inicializace biometrie:** Výzva k biometrii se spouští v `WidgetsBinding.instance.addPostFrameCallback`, aby nativní `FragmentActivity` nepadala při volání dialogu před připojením UI.
