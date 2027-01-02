# Historie změn - Sentinel Client (Android)

## 2027.01.006
### Novinky

- **Odpověď na zprávu přímo z upozornění**, jen z odemčeného telefonu a s přihlášením klíčem API.
- **Sledování nálezu nebo stroje:** každá jeho změna zazvoní (klíč API a běh na pozadí).
- **Předání služby:** otevřené kritické a převzaté nálezy s vaší poznámkou jako soukromá zpráva (na obrazovce služeb).
- **Widgety:** nový se službou dne a vaší další službou; čísla počítají Sentinely, které zvolíte.
- **Celá obrazovka u kritického nálezu ve vaší službě**, na začátku vypnutá; ukáže jen závažnost a Sentinel.
- **Záloha nastavení** do souboru zašifrovaného heslem, bez klíčů a účtů.
- **Co z telefonu odchází**, na jedné obrazovce s vypínači; hlášení o telefonu lze vypnout.
- **Hodinky:** obnovit teď, otevřít nález v telefonu, „beru na vědomí“ (na začátku vypnuté, potvrzuje se v hodinkách), vlastní upozornění s tlačítky „Za hodinu“ a „Detail“, vibrace večer před službou a při jejím začátku, ukazatel místa v dlouhém seznamu, celá jména zemí pro čtečku.
- **Soukromí v hodinkách:** jména a texty jsou v hodinkách zašifrované, po zvolené době bez telefonu se smažou, volitelně se bez zámku displeje neukazují; kopírování upozornění do hodinek lze vypnout.
- **Obrazovka „Hodinky“** říká, co hodinky opravdu přijaly, proč jsou data stará a co pomůže, ukáže, co hodinky dostanou, a provede instalací.

### Opravy

- Hodinky: „beru na vědomí“ řekne „Převzato“, až když to server přijme; jinak řekne, že se to nepovedlo a proč (chybí klíč API, bez spojení, odmítnuto).
- Hodinky se starší aplikací dostaly „0 kritických“, když některý Sentinel chyběl a některý stroj byl offline.
- Sentinel, který neodpovídal, se při widgetu nebo sestavě s hodinkami ptal každou minutu.
- Aktualizace hodinek se stahovala při každém startu, dokud hodinky čekaly na vás; automatické a ruční předání mohly psát do stejného souboru. Sama se teď stahuje jen na neměřené síti.
- Nezdařená instalace aktualizace řekne proč; balíček se před předáním Androidu ověří (jméno, podpis, novější verze).
- Selhání jednoho z pohledů Alertu už z hodinek neodstraní blokace ani glóbus.
- Data pro hodinky se sbírají, jen když jsou nějaké spárované. Přes otázku nemůže kreslit jiná aplikace.
- Hodinky: Sentinely se stejným začátkem jména jde rozlišit a každý má svou barvu.

## 2027.01.005
### Novinky

- **Pasti podrobně** (záložka Alert → Past), v obrázcích: tok země → past → nejzazší krok → výsledek, trychtýř, kam se zdroje dostaly (všechny i každá past), mapa, odkud chodí, grafy v čase s čísly po klepnutí, mapa dnů a hodin a cesta každého zdroje od spojení po blokaci. Klepnutí na uzel, pás, stupeň nebo zemi řekne, kdo to byl. Každý obrázek je i v číslech. K tomu součty, nejčastější hodnoty, hry, experiment s upozorněním a webové bludiště. Potřebuje Sentinel 2027.01.003 nebo novější a Alert s tímto přehledem; se starším to aplikace řekne. Co útočníci zadali, se ukáže, jen když to server pošle (administrátorům).

### Opravy

- **Po aktualizaci aplikace dostanou hodinky nová data samy.** Dosud měly to, co poslala starší verze, dokud se nestisklo **Poslat teď**. Sentinel, který neodpoví, se zeptá znovu při dalším spuštění.

## 2027.01.004
### Novinky

- **Hodinky: tahem do strany uvidíte jeden Sentinel zvlášť.** První pohled jsou všechny dohromady, pak každý, který jste pro hodinky vybrali; každá stránka nahoře říká, o který pohled jde. V pohledu jednoho jsou glóbus, nálezy, stroje offline, služba i útoky jen jeho.
- **Hodinky: v pohledu všech má každý Sentinel svou barvu:** na glóbu (tečka za každý, na který se ze země útočilo), v seznamu zemí i na řádcích, s legendou jmen.
- Tah doprava se vrací o pohled zpět; na prvním aplikaci zavře jako dřív. Dlaždice a pole na ciferníku ukazují všechny dohromady.
- Pohledy potřebují tuto verzi v telefonu i v hodinkách.

### Opravy

- **Hodinky: Sentinel, který měl kritické nálezy a přestal odpovídat, už hodinky nezazelení.** Kruh i nula jsou oranžové a jeho řádek říká, kolik jich bylo a z kdy.
- **Hodinky: pole na ciferníku si nechá kritická upozornění** i po poslední změně dne, místo aby ukázalo pomlčku.
- **Hodinky: nová čísla a nálezy přijdou i během příjmu aktualizace.**
- **Widget nikdy neřekne adresu Sentinelu:** ten bez čísel se jmenuje tak, jak jste ho pojmenovali, jinak „Sentinel 2“; se zámkem aplikace jen kolik jich je.
- **Zpráva připravená pro L2 je o nálezu, ze kterého jste ji otevřeli.** Nezměněný připravený text se nahradí; váš vlastní text zůstane a nový řádek se přidá pod něj.

## 2027.01.003
- **Aktualizace aplikace v hodinkách ukazuje, jak pokračuje.** Telefon říká, který pokus ze tří běží, jak dlouho to trvá, proč selhal předchozí a jak to skončilo, a obnovuje se sám. Hodinky při otevřené aplikaci ukazují, kolik megabajtů už dorazilo, nenechají mezitím zhasnout displej a řeknou, že se instaluje.
- **Odesláno znamená, že to hodinky potvrdily.** Zavřené spojení se počítalo jako hotovo, i když hodinky aplikaci zastavily a soubor neměly; telefon teď čeká na potvrzení hodinek a jinak to zkusí znovu.
- **Hodinky mají během příjmu aktualizace zůstat vzhůru:** aplikace si o to řekne, nejdéle na 10 minut, a svou část neukončí dřív, než přenos skončí. Hodinky se starší aplikací to ještě neumějí.
- **Aplikace v hodinkách už po vlastní aktualizaci nespadne.**
- **Okno Zařízení v Sentinelu o tomto telefonu ví:** aplikace každému Sentinelu, ke kterému jste přihlášeni, řekne svou verzi, model telefonu, verzi Androidu a připojené hodinky, s identifikátory, které ten Sentinel pro telefon už má. Žádnou adresu ani tajemství. Staršího Sentinelu se neptá opakovaně.

## 2027.01.002
- **Kritický nález během vaší služby** má tlačítko **Vím o tom**, které ho převezme. Když je nález starší než zvolená doba (Více → Vzhled a jazyk, na začátku 15 minut), tlačítko napíše člověku z druhé úrovně; zpráva je připravená a odešlete ji sami.
- **Widget už neukazuje čísla jako úplná, když o některém Sentinelu žádná nemá:** ten Sentinel jmenuje, „2+“ znamená nejméně dva a místo nuly je „?“.
- **Aktualizace musí být podepsané.** To, co repozitář říká o nové verzi, i kontrolní součet aplikace do hodinek přijme aplikace jen s podpisem klíčem vydání Sentinelu. Soubor, který na server dá někdo jiný, se nenabídne.
- **Aktualizace aplikace v hodinkách z telefonu:** soubor teď posílají a přijímají služby Google Play a telefon nezavírá spojení dřív, než ho hodinky přečtou. Přerušený přenos se zkusí nejvýš třikrát, spuštění aplikace a **Aktualizovat teď** už neposílají naráz a neúspěch řekne důvod.

## 2027.01.001
- Při třech Sentinelech jsou v hlavičce vidět všechny naráz, každý jen se stavem; kdy se data naposledy načetla, ukáže dlouhé podržení.

### Hodinky

- **Nový vzhled aplikace v hodinkách:** první obrazovka ukazuje stav barvou, ikonou a kruhem po obvodu a také, kterých Sentinelů se týká. Každá část je samostatná stránka s nadpisem, ikonou a kartami; stránky se střídají tahem nebo lunetou a na pravém okraji je vidět poloha. Glóbus vyplňuje vlastní stránku a točí se jen, když je vidět.
- **Sentinel bez čísel už z obrazovky nedělá otazník.** Sentinely s aktuálními čísly se sečtou a jmenují, ostatní mají po jednom tichém řádku. Ten, který jen posílá upozornění, to o sobě říká a jeho kritická upozornění, která v telefonu ještě nikdo neviděl, se počítají a hodinky zčervenají. Nic neříká jen to, že něco není známé.
- **Služba dne se vůbec nezobrazí**, když z ní není co ukázat.
- **Vypnuté Sentinely:** hodinky říkají, že počítají jen vybrané.
- **Čtyři nové dlaždice:** útoky s obrázkem glóbu, jednotlivé Sentinely, poslední kritické nálezy a služba dne. Klepnutí otevře odpovídající stránku.
- Komplikace říká, kterého Sentinelu se číslo týká, když se netýká všech.

### Opravy

- **Více → Hodinky → Poslat teď** už nevyvolá v aplikaci hlášku „Data se nepodařilo načíst“ kvůli nedostupnému Sentinelu; obrazovka u každého Sentinelu řekne, zda se poslala aktuální data, nebo je nedostupný a z kdy jeho data jsou. Ani jiné čtení na pozadí ji nevyvolá.

## 2026.12.018

### Novinky

- **Více → Hodinky** (sestavení s hodinkami): připojené hodinky a verze Sentinelu v nich, upozornění, když tam není, kdy se naposledy odeslalo a **Poslat teď**. Vybíráte, které Sentinely a co hodinky ukazují a v jakém pořadí, zda do nich jdou jména a texty (se zámkem aplikace ve výchozím stavu ne) a vibraci při novém kritickém nálezu s tichem přes noc.
- **Aplikace v hodinkách** (klepnutí na dlaždici nebo komplikaci): čísla po Sentinelech, poslední kritické nálezy, služba dne a vaše další, útoky a blokace z Alertu, stroje offline jménem a glóbus se zeměmi, odkud útoky šly. Jen ukazuje.
- **Aplikace v hodinkách se aktualizuje sama** přes telefon: po spuštění aplikace a tlačítkem **Aktualizovat teď**. Kontroluje součet, jméno, podpis a verzi. Samotnou 2026.12.018 a jednorázové povolení instalace balíčků je ještě nutné udělat přes adb.

### Opravy

- **Žádné zelené „vše v pořádku“ nad Sentinelem, o kterém se neví:** Sentinel bez údajů, se starými údaji nebo jen s upozorněními je v hodinkách jmenován a nula se pak ukáže jako „?“.
- **Hlavička v telefonu** má barvu jen podle zobrazeného Sentinelu, takže je zelená, když je ten připojený, i když ostatní jen posílají upozornění. Od tří Sentinelů jsou záložky zase na jeden řádek „stav · čas“ a posouvají se do strany.
- **Více** má stejné záložky Sentinelů jako ostatní hlavní obrazovky a věta pod „Můj účet a zařízení“ už se neuřízne.

## 2026.12.017

### Novinky

- **Sentinel na hodinkách s Wear OS:** dlaždice a komplikace s počtem kritických nálezů, strojů offline, koncem vaší služby a časem těchto čísel. Na hodinky jdou jen čísla, žádná jména ani texty, a nic se z nich neovládá. Čísla starší než 45 minut se ukážou jako pomlčka.
- Potřebuje sestavení aplikace **s hodinkami** (používá knihovnu služeb Google Play) a aplikaci pro hodinky, která se instaluje přes adb. Běžné sestavení zůstává bez knihoven Googlu. Každé sestavení dostává nabídku aktualizací svého druhu.

## 2026.12.016

### Bezpečnost

- Registrace klíče telefonu nikdy nepředvyplní uložené heslo: píšete ho. Dřív mohl kdo znal PIN telefonu přidat otisk a zaregistrovat nový klíč.

### Opravy

- Hra v pasti: názvy 4. a 5. úrovně bohatší hry Sentinel Alertu 2026.12.098; další úroveň se ukáže číslem.
- Texty u společného kanálu a vlastních upozornění už netvrdí, že upozornění dostávají jen správci: od Sentinel Commanderu 2026.12.198 je o zprávách dostávají i operátoři a čtenáři.
- Klíč, který přestal platit (nový otisk prstu), se před registrací nového odebere i ze Sentinelu, takže staré klíče nezaplní pět míst účtu.

## 2026.12.015

### Novinky

- **Rozbor od AI** u nálezu: rozbor, hypotézy, řetězec příčin a postup nápravy. Jen ke čtení, nic se nespouští. Rozbor se ukládá jako komentář nálezu, proto se před ním ptá.
- **Klíčem telefonu** se potvrzuje i (Více → Můj účet a zařízení): vaše přihlášení na webu a API klíče (seznam a zrušení, nikdy vytvoření), spárované telefony (seznam, zkouška, odebrání), zkušební upozornění (Moje upozornění), zálohy a **Zálohovat nyní** a nástěnné displeje (nastavení a odebrání). Potřebuje Sentinel Commander 2026.12.204.
- **Incidenty**: nálezy, které vznikly spolu.
- **Plánované údržby** (Více → Historie): přidání, úprava a smazání oken (hodiny a dny), ve kterých se nálezy vybraných strojů ztiší.
- **Runbooky** a u nálezu zaznamenané pokusy o opravu.
- **Potlačení pravidla IDS** ze síťového nálezu nebo z Událostí v síti, všude nebo pro jednu adresu. Upozorní, že oslabuje hlídání, chce důvod a otisk; zrušit lze jen na webu.
- **Schválení a odebrání stroje podepisuje klíč telefonu** (otevře ho otisk prstu), takže se heslo neposílá a zvládnou to i účty s druhým faktorem. Telefon se jednou zaregistruje plným přihlášením. Potřebuje Sentinel Commander 2026.12.204 a telefon s bezpečnou čtečkou otisků; jinak funguje po staru.
- **Stroje čekající na schválení** jsou v Strojích nahoře s tlačítky **Schválit** a **Zamítnout**; stejná dvě tlačítka má i stránka stroje. Smí jen superadmin; změna chce otisk.
- Stránka stroje: **Smí být vypnutý** (jeho mlčení se nehlásí) a **Odebrat stroj**.
- Security Center u stroje: **Přijmout riziko** (7, 30 nebo 90 dní, s poznámkou) a **Odvolat přijetí**.
- Stránka stroje: **Skupina**, **Poznámka** a ověření dostupnosti (ping a porty).
- Tiché hodiny lze **vypnout a zapnout** (Historie a ignorované → Pravidla ztišení).
- **RT tikety:** seznam, převzetí, komentář a změna stavu.
- **Dokumentace a správa serveru:** dokumentace v prohlížeči, data posledních změn nastavení a restart služby s varováním.

### Vylepšení

- Čekající stroj se už nepočítá mezi ty, které se neozývají, ani ve widgetu.

## 2026.12.014

### Novinky

- **Přidat displej** (Více): naskenujte QR kód nového Sentinel Dashboardu, vyberte Sentinel a potvrďte otiskem. Displej dostane klíč, kterým lze jen číst nástěnku. Potřebuje Sentinel Commander 2026.12.203.

### Vylepšení

- Pod upozorněním na nález jsou tlačítka **Detail**, **Ověřit** a **Za hodinu** (místo **Vzít si**). **Ověřit** otevře nález, nejdřív se zeptá a ukáže výsledek; nález, který už neplatí, Sentinel vyřeší.
- **Ověřit** je i v nabídce nálezu.

## 2026.12.013

### Novinky

- **Uspání jednoho Sentinelu** (jeho upozornění → Uspat upozornění): na 1 hodinu, 8 hodin, do zítřejšího rána, 7 dní, do zvoleného času, nebo dokud ho nezapnete. V Androidu se z něj pak nic neukáže, ani připomenutí; nálezy a historie zůstávají. Hlavička říká, do kdy, a jedním klepnutím ho zapne. **Kritické pouštět** je ve výchozím stavu vypnuté.

### Vylepšení

- S více Sentinely už hlavička neopakuje stav připojení řádkem pod nadpisem ani čas obsahu pod dlaždicemi.
- **Zakázat snímky obrazovky** (Více → Zámek a otisk, ve výchozím stavu vypnuto); skryje obsah v přehledu aplikací i na Androidu starším než 13.
- Na tabletu a na telefonu naležato stojí záložky vedle stránky; popisky pod záložkami rostou s písmem telefonu, pokud se vejdou.
- Heatmapa: čísla v buňkách a součty, nejvytíženější stroje nahoře, celá jména, klepnutí otevře stroj.
- Grafy naměřených hodnot a porovnání ukazují čas a jednotku a mají popis pro čtečku; porovnání má jednu časovou osu.
- Zkratky u ikony aplikace: Nálezy, Upozornění, Kdo má službu.
- Jazyk se může znovu řídit telefonem a Android 13+ ho nabízí i ve svém nastavení aplikace.
- Šetrný interval načítání: 5 minut.
- Widget se na pozadí obnovuje i pro Sentinel s klíčem bez upozornění; u přihlášení heslem nastavení Sentinelu říká, proč čísla stárnou.
- Přepínače mají popisek pro čtečku.
- Porovnání strojů už nespadne na bodu bez hodnoty.

## 2026.12.012

### Vylepšení

- Se třemi a více Sentinely jsou všechny vidět: tři se dělí o řádek hlavičky.
- Hlavička se při čtení dolů sbalí na jeden řádek, přejetím po ní se přepíná mezi Sentinely a uvede i Sentinel, který není zobrazený a jen posílá upozornění nebo neodpovídá. Údaj, z kdy je obsah, stojí na kartě spojení.
- Záložka Nálezy ukazuje počet kritických a vysokých; druhé klepnutí na záložku vrátí na začátek; hledání všude (nálezy, stroje, adresy) ze všech záložek.
- Karty i v Bezpečnosti, Alertu a Více, v tmavém vzhledu lepší kontrast; volitelné barvy podle tapety (Android 12+); vyřízený nález plynule zmizí; při prvním načtení kostra obsahu místo kolečka.
- Před úvodní obrazovkou už není holá tmavá plocha; na obrazovce Více je nad hledáním mezera.
- Nálezy jsou rozdělené na nové od poslední návštěvy, dnešní a starší; při řazení podle závažnosti zůstávají kritické nahoře. Nové jsou tučně.
- Přejetí doprava nález vyřeší (lze vzít zpět), přejetí doleva ho odloží.
- Každý nález říká závažnost slovem; skupina ukazuje své stroje bez rozbalení.
- U jednoho nálezu vybraného dlouhým stiskem se lze zeptat AI, nebo nechat jen jeho stroj.
- Prázdný seznam říká, kdy se naposledy něco vyřešilo a kolik za týden.
- Nález lze sdílet jako text s nahrazenými stroji, adresami a odkazy; text se nejdřív ukáže.
- Bezpečnost nahoře říká, kolik adres čeká na rozhodnutí a která je nejhorší; řádek ukazuje vlajku země a poslední pokus.
- Celou skupinu útočících adres lze zablokovat najednou po jejich zobrazení; blokaci lze vzít zpět z hlášky, která po ní následuje.
- Zneužívané zranitelnosti, které lze opravit, jsou nahoře.
- Alert: číslo pod glóbusem otevře statistiky; živý seznam má tlačítko Zablokovat, výběr služby a dá se pozastavit.
- Stroje lze řadit podle problémů, disku nebo jména; řádek má ikonu systému, proužek nejplnějšího disku, „offline od“ a údržbu a skupiny lze sbalit.
- Stránka stroje ukazuje nahoře posledních 24 hodin disku a teploty procesoru.
- Zvuk a vibraci každé závažnosti lze vyzkoušet a nastavit.
- Upozornění na nález má tlačítka „Vzít si“ a „Za hodinu“; upozornění jedné závažnosti leží u sebe s počtem.
- Klepnutí na stálé oznámení ukáže spojení. Lze zapnout ranní souhrn noci.
- Nález, který sami vyřešíte, odstraní své upozornění bez zvuku (vyžaduje Sentinel Commander 2026.12.200).
- Nálezy o změněných souborech se stejnými přihlášeními přes SSH jdou potvrdit najednou jako plánovaná změna, s poznámkou (potřebuje Sentinel 2026.12.200).
- Po aktualizaci aplikace krátce řekne, co je nového; znovu je to ve Vzhledu a jazyku.
- Průvodce po přidání prvního Sentinelu: Sentinel (i jen pro upozornění), upozornění, zámek otiskem, baterie.
- Hlášení problému nabídne přiložit technický výpis, který nejdřív uvidíte; bez adres, názvů, klíčů a nálezů.
- Nová obrazovka Diagnostika: spojení, poslední chyba, služba na pozadí a verze serveru.
- Widget má druhou, větší velikost s posledním kritickým nálezem; se zámkem aplikace jen s jeho časem.

## 2026.12.011

### Vylepšení

- Sentinel, na který telefon nevidí, lze přidat jen pro upozornění: název, adresa a párovací kód z webu. Přihlášení se doplní později, párování zůstane.
- Nový vzhled hlavních obrazovek: hlavička barvou i slovy říká, jak je každý Sentinel připojený; nálezy jsou v kartách.
- Tlačítkem lze nahlásit problém: otevře nové issue s vyplněnou verzí aplikace.
- Při startu je vidět verze aplikace.
- Stálé oznámení o připojení už nedává na ikonu aplikace číslo.
- Aplikace hledá novější verzi ve svém úložišti balíčků a nabídne její instalaci; před instalací se ptá Android. Lze vypnout v nabídce Vzhled a jazyk.

## 2026.12.010

### Opravy

- Když kritickým upozorněním brání zvonit režim Nerušit, červený pruh to řekne a ťuknutí otevře nastavení režimu Nerušit.
- Chyba při dotazu na naměřené hodnoty serveru už nezahodí nově načtené nálezy.
- Každý požadavek má vlastní časový limit: server, který spojení přijme a neodpoví, už nezablokuje všechny další požadavky.
- Pozdě došlá odpověď s logem už nepřepíše log otevřený po něm.
- Neúspěšné přihlášení řekne, co je špatně a co zkusit; k potvrzení se nabízí jen certifikát, který neprošel ověřením.
- Historie nálezů a heatmapa ukazují odpověď na poslední filtr, ne tu, která přijde pozdě.
- Živý log jde po ukončení nebo chybě připojit znovu, tlačítkem nebo návratem do aplikace.
- Hledání ve Více se při dalším hledání ptá na stroje znovu; služba se objeví, až je její Sentinel dostupný.
- Stránka wiki s `?` nebo `#` v názvu otevře správnou stránku.
- Poškozený seznam uložených Sentinelů už nenechá aplikaci po startu prázdnou: vyzve k novému přihlášení a data ponechá.

### Bezpečnost

- S API klíčem se heslo už neposílá s každým požadavkem, jen tam, kde server musí poznat osobu.
- Zkopírované nálezy, zprávy, logy a řádky z pasti jsou označené jako citlivé: Android 13 a novější je v náhledu neukáže.
- Nálezy, jejich detaily a naměřené hodnoty uložené v telefonu jsou šifrované; odhlášení smaže klíč.
- Zámek se může ptát už po 1 minutě mimo aplikaci místo po 5.
- Když se změní certifikát serveru, ukáže se potvrzený i nový otisk vedle sebe, s vydavatelem a platností.
- Androidové knihovny sestavení se ověřují proti zapsaným otiskům.

### Výkon

- Cyklus se už neptá na dvě věci, které nikdo nečte; naměřené hodnoty se čtou jen při otevřené obrazovce serveru.
- Když se nic nezměnilo, aplikace nezapisuje uložená data a nepřekresluje obrazovky.
- Živý log kreslí řádky po dávkách a při posunu nahoru je přestane sledovat.
- Prohlížeč logů prochází soubor jednou, ne s každým písmenem hledání.

### Vylepšení

- Seznam nálezů si pamatuje filtry, hledání a řazení; řadit jde podle závažnosti, od nejnovějších nebo podle stroje a převzaté a odložené jde skrýt.
- „Vybrat“ a „Vybrat vše“ označí víc nálezů; kromě vyřešení a ignorování je jde najednou odložit nebo převzít.
- Údržba stroje i skupiny trvá 30 minut, 1 hodinu, 4 hodiny nebo do rána.
- Bezpečnost a Stroje se po návratu na starou stránku načtou znovu a říkají, z kdy jsou.
- Přihlášení spolupracuje se správci hesel, na požádání ukáže heslo a k adrese bez `https://` ho doplní.
- Okno pro zablokování adresy hned řekne, že adresa není veřejná.
- Wiki a historie změn ukazují bloky kódu, tabulky, tučné písmo a kód a dlouhé texty se otevřou rychle; wiki ukazuje čas v čase telefonu.
- Logy a chyby systému vypadají jako ostatní seznamy; úrovně logu jsou česky a dost velké na ťuknutí a tlačítka s ikonou říkají, co dělají.

## 2026.12.009

**Shrnutí:** Zprávy mezi lidmi, kteří používají stejný Sentinel (server 2026.12.198 nebo novější).

### Security

- Klíč telefonu platí 90 dní. Aplikace i služba na pozadí ho samy prodlužují; do kdy platí, ukazuje nastavení Sentinelu. Odhlášení nebo odebrání Sentinelu zruší klíč, který si aplikace vytvořila; ručně zadaný klíč zůstává.
- Poslední konverzace zůstávají v telefonu zašifrované a odhlášení je smaže.
- Klíč telefonu potřebuje k zprávám právo navíc. Nové přihlášení ho dostane, starší klíč ho dostane po otisku prstu.
- Texty lidí jsou jen text. Odkazem je jen adresa, u které je na první pohled vidět, kam vede.
- Když se zpráva smaže, její text zmizí bez zvuku z upozornění i z historie v každém telefonu, kam došla.
- Zamčenou aplikaci otevře jen její majitel: otiskem, PINem, heslem nebo klíčem uloženým v telefonu. Jiný člověk nebo jiný klíč znamená nové přihlášení, které nejdřív smaže, co bylo uložené.
- Když služba upozornění řekne, že telefon odebrala, nic se nesmaže. Aplikace požádá o nové spárování, jednou za hodinu zkusí, jestli to ještě platí, a historie zůstane, dokud ji nesmažete nebo se neodhlásíte.
- Párovací kód jiného Sentinelu aplikace odmítne; když to nejde ověřit, řekne to.
- Opakované přihlášení v otevřené aplikaci odebere ze serveru předchozí klíč tohoto telefonu.
- Na zamčeném telefonu je u zprávy jen „Zpráva“ a název Sentinelu, když je v Androidu skrytý citlivý obsah.

### Improvements

- Trvalé upozornění říká u každého Sentinelu jeho skutečný stav slovy aplikace: „připojeno“ jen když opravdu odpověděl, jinak například „jen upozornění“, „bez spojení“ nebo „přihlášení neplatí“.
- Společný kanál, soukromé zprávy a diskuse u nálezů, s počtem nepřečtených a doplňováním jmen po @.
- Jedním klepnutím napíšete tomu, kdo má právě službu.
- Bez spojení jde číst, co je uložené. Neodeslaná zpráva to řekne a text zůstane; nic se neodešle dvakrát.
- Soukromá zpráva a zmínka přijdou jako upozornění ve vlastní kategorii Androidu, podle rozvrhu a nikdy jako kritické.
- Detail nálezu ukazuje poslední komentáře.
- Starý živý chat mezi prohlížeči je pryč.
- Past: u každé služby kromě SSH je seznam toho, co na ni přišlo, třeba požadavky HTTP s programem, který je poslal, řádky z telnetu a Redisu nebo verze, server a hráč při přihlášení do Minecraftu; klepnutí ukáže, kdo a kdy to poslal. Co může být heslo, se neukazuje. Potřebuje Alert 2026.12.093.
- Po více než 7 dnech bez služby upozornění aplikace jednou řekne, že starší zprávy už nepřijdou, a odkáže na nálezy.
- Pozdější zpráva se neztratí, když se na Sentinelu opravily hodiny.
- Vaše upozornění mají názvy i pro druhy „Sentinel sám“ a „Zprávy mezi lidmi“.
- České texty říkají „Připojeno“ a „bez spojení“ místo Online a offline, i ve stálém oznámení a na ploše.

## 2026.12.008

**Shrnutí:** Víc Sentinelů v jedné aplikaci, nový vzhled se slovy z webu a šifrovaná upozornění bez VPN. Android 8 nebo novější.

**Aplikace má nové označení (`cz.foxikiot.sentinel`) a podepsané APK:** Android ji nainstaluje vedle staršího sestavení. Přihlaste se a spárujte telefon znovu, starou pak odeberte.

### Security

- Aplikace mění jen nálezy, blokace, schválení, údržbu a vaše vlastní upozornění; správa serveru je jen na webu.
- Blokace, schválení a údržba chtějí pokaždé otisk prstu nebo PIN.
- Každý Sentinel má vlastní přihlášení, klíč a certifikát; klíč smí jen číst a dělat to, co aplikace nabízí.
- Se skrytým citlivým obsahem v Androidu ukáže zamčený telefon jen závažnost a název Sentinelu. Když v Androidu povolíte veškerý obsah, je text na zamčené obrazovce čitelný; žádná aplikace tomu nezabrání.
- Obrazovka zůstává u Sentinelu, pro který se otevřela, ať jinde vyberete cokoli, a každá otázka před změnou ho jmenuje.
- Zámek se vrátí po 5 minutách mimo aplikaci, jeho vypnutí chce otisk a v přehledu aplikací skryje obsah (Android 13). Na zamčené obrazovce nejde změnit adresa Sentinelu.
- Jiná adresa nebo jméno je jiný Sentinel: staré nálezy, upozornění a párování se smažou. Nové párování platí, až potvrdíte otisky.
- Párovací kód jde načíst i z obrázku, také bez fotoaparátu. Zkušební zpráva zvoní.
- Texty ze serveru přicházejí v jazyce aplikace.
- Znaky, které nejsou vidět nebo obracejí pořadí textu, se vypíší číslem, třeba v příkazu čekajícím na schválení.

### Improvements

- Pět záložek: Nálezy, Bezpečnost, Alert, Stroje, Více. Nejnaléhavější je první; stejný problém na více strojích je jeden řádek. Každý řádek má tlačítka Vyřešit a Ignorovat a obojí jde vrátit.
- Všechny obrazovky jsou jednoduché husté seznamy, i s velkým písmem a s telefonem na šířku; Více najde každou obrazovku i stroj podle jména.
- Světlý a tmavý vzhled, výchozí je podle telefonu.
- Každá hlavní obrazovka říká, jestli je aplikace připojená, jen dostává upozornění, nebo je bez spojení, a má jeden přepínač Sentinelů se stavem každého z nich. Stálé oznámení jmenuje všechny.
- Řádky nálezů a strojů jsou oddělené, jemně podbarvené podle závažnosti, s výrazným levým okrajem; při více Sentinelech nese každý řádek jméno toho svého na jeho barvě. Hromadně jde vyřešit jen to, co je vidět.
- Nová ikona a pod ní název Sentinel App.
- Zpět vede z každé záložky nejdřív na nálezy a teprve odtud ven z aplikace.
- Detail nálezu zkrátí dlouhé seznamy cest, otevře dřívější nálezy z historie a po Odložit nabídne Vrátit jako seznam.
- S více Sentinely končí každý seznam řádkem o těch, které neodpovídají, a schválení, chat i přehledy říkají, čí jsou. Stroje s nálezem jsou první a hledání otevře, co najde.
- Detail říká, proč nález vadí a co s ním.
- Upozornění chodí šifrovaně přes vlastní službu, i mimo síť.
- Služba na pozadí se znovu spustí, když ji Android ukončí, každých 15 minut a po každé změně sítě se sama zkontroluje a řekne, od kdy do kdy upozornění nechodila. Telefon drží vzhůru jen chvíli kolem zprávy a aplikace se přestane ptát, když ji opustíte.
- Červený řádek varuje, když by Android nenechal kritická upozornění zazvonit, s tlačítkem do nastavení; upozornění, které přišlo bez zvuku, zazvoní jednou, až se zvuk vrátí. Stará tichá upozornění uvolní místo novým.
- Rozvrh určuje, kdy upozornění zvoní, s výjimkami, svátky, připomínkami a službou; každý druh zprávy má vlastní cestu a zálohu.
- Záložka Alert: glóbus na tmavém nebi se třemi čísly a vytahovací panel s živým proudem útoků, statistikami, pastí a zařízeními, přihlášená přes Sentinel.
- Past podrobně: 24 hodin, 7, 30 nebo 90 dní, služby podle účelu, pokusy v čase. Klepnutí na službu ukáže adresy, zkoušená jména a všechny příkazy celé; klepnutí na příkaz, kdo a kdy ho napsal, dlouhý stisk ho zkopíruje.
- Hra pro útočníky: kdo ji našel, kdo hrál, jak daleko došel, a průběh každého hráče.
- Widget na plochu s počtem kritických nálezů a strojů, které se neozývají.
- Služby jsou kalendář: kdo má který den L1 a L2, vaše dny jsou zvýrazněné, nahoře kdo slouží teď a kdo další.
- Kdo má službu, dostane připomínku v 18:00 den předem a na začátku, pokud si ji nevypne. Stálé oznámení a Nálezy říkají, do kdy služba trvá, i bez spojení.
- Historie upozornění ve Více: co telefon ukázal za posledních 30 dní, nejvýš 500, a jestli to zazvonilo nebo proč ne. Je šifrovaná, jen v telefonu a zmizí se svým Sentinelem.
- Stálé oznámení říká při zavřené aplikaci „Online“ a co platí pro všechny Sentinely, řekne jen jednou.
- Upozornění se lépe čtou: nahoře Sentinel a závažnost v její barvě, pak co se stalo, stroj a podrobnosti po řádcích.
- Nové obrazovky: události a zařízení v síti, zranitelnosti podle CVE, hledání v záznamech.

### Fixes

- Nepřečtený seznam se už neukazuje jako prázdný a odmítnutí řekne důvod.
- Když není jisté, zda se změna provedla, aplikace to řekne.
- Časy jsou v časovém pásmu telefonu.
- Kritické nálezy, které vznikly při výpadku přímého spojení, se ohlásí po jeho obnovení.
- Kritická upozornění a připomínky zazvoní i hned po restartu telefonu nebo vypnutí režimu letadlo a když je Android spojí do skupiny.
- Připomenutí nálezu přijdou, i když telefon spí; první nahradí samo upozornění, takže jsou vidět nejvýše dvě. Když byl telefon vypnutý, řekne jeden řádek, kolik kritických nálezů čeká.
- Sentinel, který ještě nikdo neotevřel, je zamčený, ne s neplatným přihlášením.
- Připomínky a rozvrh se řídí časovým pásmem telefonu i bez otevření aplikace.
- Aplikace otevřená z upozornění na zamčeném telefonu se znovu zeptá na otisk.
- Jeden uložený údaj, který Android neumí přečíst, už nezastaví celou aplikaci.

## 2026.12.007

**Shrnutí:** Kritické nálezy se opravdu ohlásí, režim 24/7 přežije restart i odmítnutí a aplikace řekne, když data nepřečetla.

### Security

- Odmítnuté heslo se znovu neposílá, dokud se nepřihlásíte nebo nedáte zkusit znovu, takže aplikace už nezpůsobí blokaci své adresy.
- Odhlášení zastaví i režim 24/7, smaže z telefonu API klíč a uložené nálezy a klíč na serveru zneplatní. Nové přihlášení klíč zařízení nahradí, nepřidává další.
- Klíč ani heslo nejdou s přesměrováním na jiný server.

### Improvements

- Mazání a ignorování se nejdřív zeptá; seznam ignorovaných funguje a nález jde vrátit.
- Hodnoty ve formulářích zůstávají: posílají se jen změněná pole a editor konfigurace neuloží, co nepřečetl.
- Když se data nepodaří načíst, obrazovka řekne proč, místo „čisto“.

### Fixes

- Kritické nálezy se ohlásí ze všech okruhů, podle závažnosti uložené u nálezu.
- Režim 24/7 se obnoví po restartu telefonu, aktualizaci aplikace i odmítnutí serverem; jeho notifikace ukazuje skutečný stav.
- Dialogy pracují s nálezem, ze kterého byly otevřeny; nálezy stroje se hledají podle přesného jména.
- Znovu funguje: odložení, falešný nález, potvrzení v třídění, směr sloučení, výstup SSH, skóre zdraví, poznámky a údržba agentů, přepínače pravidel a vzorů.
- Druhý faktor se jen zobrazuje: mění se ve webovém rozhraní.

## 2026.12.006

**Shrnutí:** Aplikace se zase dá sestavit, vypadá jako Sentinel a má přehledy bezpečnosti jen pro čtení.

- **Opraveno: aplikaci nešlo sestavit.** 2026.12.005 přidala `flutter_secure_storage` vedle `package_info_plus ^10.1`, což `pub` nevyřeší (každý chce jiný `win32`), a dva widgety volaly `tr` bez importu. `package_info_plus` je nově `^9.0.1`, import je doplněn a `flutter analyze` nehlásí žádnou chybu ani varování.
- **Motivy:** stejné předvolby jako ve webu Sentinelu a v Alertu — auto (podle systému), tmavý, světlý, midnight, terminal, sepia, vysoký kontrast — v Nastavení; volba se ukládá i k účtu (`/api/user/theme`). Obrazovky berou barvy z jedné palety (`lib/theme/app_theme.dart`) místo 450 dvojic tmavá/světlá.
- **Nové obrazovky** (Více → Bezpečnost): Zranitelnosti, Security Center, Aegis sondy. Jen pro čtení; neúspěšný požadavek řekne důvod místo prázdného seznamu.
- **Z repozitáře odstraněn hotový APK.** `release/sentinel_client-latest.apk` (květen 2026, 52 MB) obsahoval starý výchozí klíč a údaje o prostředí, kde byl sestaven. Aplikaci si sestavte sami.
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
