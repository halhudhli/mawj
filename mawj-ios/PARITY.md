# Mawj Swift ↔ tablet parity

The rule: the Apple version is the tablet version (mawjStage on). Only two things differ:
the language (Swift) and the آيفون / آيباد / تلقائي switch. Each tablet feature is carried over
whole, done the Apple way (UserDefaults / Keychain / Files app, background URLSession, the iOS
player stack, share sheet, PiP, AirPlay). Where the mechanism differs it is noted.

Status: **done** · **partial** · **missing** · **n/a** (TV-only or impossible on iOS, with the reason).

## Navigation and tabs

| Tablet | Swift | Status | Note |
|---|---|---|---|
| Tabs: الرئيسية، أفلام، مسلسلات، أنمي، قوائمي، البحث، المكتبة، البث المباشر؛ the profile picture opens the settings | same order; أنمي follows «قسم الأنمي»، قوائمي follows the lists switch; on the slim rail the profile picture opens the settings (batch 5) | done (batch 6) | the settings are the profile picture at the top of the rail and at the end of the dock; البث المباشر shows once a playlist is added; «الشريط» picks the tabs |
| Slim see-through rail (tablet width) | TabRail under the new look (آيباد) | done | |
| Floating dock (phone width) | TabBar dock (آيفون) | done | on a narrow iPhone with many tabs it scrolls sideways (each target ≥ 44 pt) |
| iPhone rotation and measures | every page turns (portrait / landscape), «تلقائي» is always the iPhone layout on an iPhone, the 440 pt column only on wider non-phone screens, tall pictures capped at 85% of the screen height | done | |
| Hide navigation on scroll (setting, off by default) | «الشريط» → إخفاء الشريط أثناء التمرير | done (batch 6) | iOS: a drag over the pages hides the dock/rail |

## Live TV

| Tablet | Swift | Status | Note |
|---|---|---|---|
| البث المباشر tab: M3U links and files, Xtream, favourites, categories, search, last channel, now/next, guide sheet, XMLTV (gzip) with auto-detect | LiveTvView, LiveTvSourcesView (batch 6) | done | Xtream sign-in in the Keychain, playlist files kept in Files → Mawj → LiveTV; Stalker portals missing |

## Home

| Tablet | Swift | Status | Note |
|---|---|---|---|
| «مدّ الليلة» stage | StageHero | done | |
| Hero trailer (setting, off by default; YouTube resolved and played in-app) | StageTrailer «إعلان الواجهة» | done (batch 2) | iOS: muted embedded YouTube player (WKWebView) بدل محلّل البث في أندرويد |
| متابعة المشاهدة | ContinueRow | done | |
| بوصلة المزاج | MawjMoodCompass | done (batch 1) | |
| ماذا يُشاهَد الليلة؟ (tonight card) | TonightCard | done (batch 7) | mood + kind picks, and a request in words answered by Gemini from the catalogue |
| الجزر (collections as islands) | MawjIslands (island shapes, sea routes, compass rose) | done (batch 6) | |
| Collections / folders, collection editor | المجموعات (editor, folder page with source tabs, Nuvio JSON import/export, account sync) | done (batch 6) | sources: addon catalogs and TMDB (discover, studio, network, person, film collection, TMDB list); public Trakt lists as sources (batch 16) |
| Catalog rows with horizon titles | CatalogRow | done | |
| «التالي» strip on home, countdown page | NextStrip, UpcomingView | done (batch 2) | world schedule: «العالم» tab in «قريباً» (TVmaze, batch 16) |
| لأنه تمت مشاهدة… | BecauseRow (hidden under the new look, as on the tablet) | done | |
| Top 10 numerals (hidden under the new look) | TopTenRow | done | |
| Discovery queue (swipe cards) | DiscoveryQueueView | done (batch 5) | |
| Screensaver | MawjScreensaver after 3 idle minutes (batch 10) | done | iOS: inside the app only |

## Title page

| Tablet | Swift | Status | Note |
|---|---|---|---|
| Stage, centred logo, genres | DetailView stage | done | |
| خط الحلقات | MawjEpisodeLine | done (batch 1) | TMDB episode scores |
| لماذا قد يعجب | MawjWhyCard | done (batch 1) | |
| Episodes list, seasons | episodes() | done | |
| Cast row → person page | castRow → PersonView | done (batch 2) | |
| Similar / recommendations | similarRow | done | |
| Companies chips → company page | CompanyChips → StudioPage | done | |
| Media hub (backdrops, posters, logos, videos) | mediaGallery | partial | logos and videos missing |
| Where to watch | done | done | |
| Episode map, time left, countdown, calendar, release reminder | IdeasTitle | done | |
| Share card | done | done | |
| Personal notes, watched outside | TitleNotes | done (batch 2) | notes in UserDefaults (in the backup) |
| Parents guide | CompanionCard (Gemini) | done (batch 3) | |
| رفيق موج: free question, trivia, character guide, parents guide, soundtrack, filming locations, book vs screen, ending explained | CompanionCard | done (batch 3) | Gemini key now passed to the iOS build from LUXO_GEMINI_KEY (length only in logs); links to maps/music apps not yet tappable |
| Franchises (collections of parts) | FranchiseRow «السلاسل» | done (batch 4) | films via TMDB collections; series universes and anime franchises (AniList, three levels of relations) in «السلاسل» (batch 16) |
| Quotes saved from the player | «حفظ العبارة» tile, «العبارات المحفوظة» on the title page with share cards (batch 10) | done | |

## Person and company pages

| Tablet | Swift | Status |
|---|---|---|
| Person page (photo, known for, filters, films / series apart) | PersonView | done (batch 2) |
| Actor extras: progress, start here, marathon, photos, voice roles | PersonView | done (batch 2) — progress matches by title name |
| Actor extras: best collaborators, compare, six degrees, still quiz, world map, facts (Gemini), birthday | ActorExtras (batch 9) | done — six degrees searches up to two steps; birthday is a yearly local notification |
| Company page («قاعة العرض» hall) | CompanyHallHeader: screen, curtains, decades film strip (batch 11) | done |

## Streams

| Tablet | Swift | Status | Note |
|---|---|---|---|
| Sources sheet, filters, badges, RD / TorBox | StreamsView | done | |
| Stream ranking, hide CAM | switches «ترتيب المصادر حسب الجودة»، «إخفاء نسخ الكام» | done (batch 4) | |
| Compact stream info | four lines (الدقة، الصورة، الصوت، الحجم), full addon text when off (batch 8) | done | |
| Smart source (auto pick) | bestSource | partial | |
| Play on TV | done | done | |
| Download | Downloads | done | background URLSession بدل WorkManager |
| Multi-connection download | 8 ranged background URLSession parts joined at the end (batch 8) | done | iOS: background URLSession; a part with no resume data starts again |

## Player

| Tablet | Swift | Status | Note |
|---|---|---|---|
| Player look (top row, gold ring, glass dock, skip pill) | stage controls | done | |
| «المزيد» as «أدوات موج» tiles in groups | toolsSheet | done (batch 1) | |
| Subtitles from file, encoding fix, delay per title, fonts | done | done | encoding via mpv sub-codepage=auto بدل محلّل الترميز في أندرويد |
| Series memory (audio, subtitle, speed per series) | seriesMemory | done (batch 4) | UserDefaults per title |
| Episode quiz, who in scene | «أدوات موج» tiles → Gemini | done (batch 3) | |
| Subtitle translate (Gemini), companion voice | «ترجمة للعربي» tile (kept in Caches), mic + read aloud in رفيق موج (batch 7) | done | iOS: SFSpeechRecognizer (ar-SA) and AVSpeechSynthesizer |
| Audio FX, colors, A-B, screenshot, bookmarks, sleep, stall guard, skip intro | done | done | |
| Picture pack (MEMC / Anime4K / deband), sound pack | smooth motion (interpolation + display-resample), deband, loudness match, per-headset audio delay (batch 11) | partial | Anime4K needs its GLSL shader files bundled (not done); headphone surround not built |
| Film reel while scrubbing | — | missing | |
| GIF clip, scene wallpaper, share scene | player tiles (batch 10) | done | GIF and the still go to Photos (iOS has no wallpaper API) |
| Ambient glow | edge glow from the scene's average colour every 4 s (batch 10) | done | |
| Filler guide / skip | «حشو / مختلط» badges, next episode passes filler (batch 7) | done | animefillerlist.com, kept a week |
| Previously on | «سابقًا في…» card before the episode after a week away (batch 7) | done | |
| External player | — | n/a | iOS: «فتح في» share sheet instead |
| PiP | done | done | AVKit-style PiP via the mpv bridge |

## Search

| Tablet | Swift | Status |
|---|---|---|
| Search, suggestions, recents | done | done |
| Describe search (text) | sparkles button in search | done (batch 3) |
| Voice search, image search, quote finder | search tools row (batch 7) | done |

## Library and profile

| Tablet | Swift | Status | Note |
|---|---|---|---|
| Library, lists, custom lists | done | done | |
| Profile hub (Mawj Pass, halls), membership card, profile cover | ProfileView, MembershipCard, ProfileCover (batch 16) | done | |
| ذوقي: heatmap, diary as journal log, achievements, challenge, wrapped, tier list, unfinished, time budget | ProfileView | done (heatmap, diary: batch 4) | |
| Taste bento | TasteBentoView (batch 9, 16) | done | title, hours, kinds, monthly mood, longest series, actors (with details), world map, taste twin, share |
| Kids profile + daily limit, private mode | done | done | |
| Watch together | WatchTogetherView (batch 9) | done | profiles' lists read from the account |
| Guess game, choice wheel | GuessGameView, PickWheelView | done (batch 5) | |
| Anime season calendar (AniList) | AnimeSeasonView (batch 9) | done | |
| YouTube hall (with ad block) | YouTubeHallView (batch 11) | done | iOS: WKWebView, WKContentRuleList blocking ad hosts, ad cards hidden, playing ads skipped |

## Settings

| Tablet page | Swift | Status |
|---|---|---|
| Account, profiles, Trakt, addons, plugins, media servers | account, addons, Trakt, services; خوادم الوسائط: Jellyfin/Emby sign-in, sources in the list, library browsing (batch 8) | partial (plugins missing: the tablet runs JavaScript scrapers from plugin repositories; iOS would need a JavaScriptCore runtime with the same fetch/cheerio shims — not built) |
| Appearance: worlds, theme by time, theme studio, splash, fonts, poster customization | worlds, theme studio, شاشة الافتتاحية, الخطوط (bundled + added ttf/otf via CTFontManager), البطاقات (batch 8) | done |
| Playback, streams, continue watching, homescreen, meta screen settings | التشغيل (incl. external player: VLC, Infuse, Outplayer, nPlayer), متابعة المشاهدة (wide / poster), الرئيسية (hero on/off and style, rows hide / rename / reorder) (batch 8) | partial (meta-screen section toggles, stream badge packs missing) |
| Notifications | التنبيهات | done (local notifications بدل Android channels) |
| Downloads, debug logs / crash reader | done | done |
| ميزات موج (all 147 switches) | see «Switches» below | partial |

## Look touches

moonRatings, horizonLine, finishedStamp, mawjWorlds, worldVideo, themeByTime, mawjPlayerLook,
mawjAnimatedIcons — done. moonLoader, filmGrain, sceneArt, swashTitles, journalLog, ticketCards (the «التالي» strip) — done (batch 4).
heroTilt (CoreMotion), timeTint — done (batch 5).
islandsChart — done (batch 6). posterRotate, animatedCatalog (glint over company chips), ambient sea and UI sounds (the tablet's CC0 recordings as m4a) — done (batch 10).

## n/a on iOS

- TV-only switches (tvLite, tvRemote, tvPlayerKeys, tvPrefetch, tvStagedDetails, tvFastStart, tvSea, googleTvRow): this app is not the TV app.
- safeHwdec: a Qualcomm Android fence leak; iOS decodes through VideoToolbox.
- youtubeAdFreeApp: depends on an Android package.

## Switches (tablet → Swift)

Same feature under another Swift name: playerAbLoop → abLoop, playerScreenshot → screenshot, audioFx → nightAudio,
videoColors → pictureColors, calendarAdd → calendar, choiceWheel → pickWheel, timeLeft → finishPlan, watchMemories → memories,
mediaHub → mediaGallery, companiesRedesign → studioPages + companyHall, finishedStamp → completedStamp, mawjUiSounds → uiSounds,
mawjAmbientSea → ambientSea, mawjAnimatedIcons → animatedIcons, mawjPlayerLook / luxoDesign / luxoDock / horizonLine → mawjStage,
moonRatings, journalLog, ticketCards → parts of mawjStage, smartSource → bestSource (partial), wrapped → yearInMawj, achievements → badges,
profileHub / passTilt → «حسابي» halls (card and cover: not yet), glowLevel → ambientGlow.

Batch 12 (new): widgetNext (WidgetKit extension «الحلقة القادمة», small / medium / large, shared app-group file; the CI signs the
IPA ad-hoc with the group entitlement and SideStore re-signs; the group is looked up by the app's own bundle id first because
SideStore adds its team id), seriesStatus (renewed / cancelled / ended / in production at once, and the day before a finale),
releaseReminders («نبهني لما ينزل» on unreleased films, «متابعة» on the person page with new-work alerts), saveImages (long press
in «الوسائط»), trailerFit (the whole trailer, letterboxed, instead of cropped), arabicTranslate (story and biography through Gemini,
cached on the device, «النص الأصلي» button; people's names stay as TMDB gives them), kidsProfile (code to turn it on/off, titles
not rated G / PG / TV-Y / TV-G / TV-PG / U … in US, GB or SA are covered until the code is entered), kidsTimeLimit, privateMode
(shows the option), secondScreen (what the linked screen plays: picture, episode, cast, behind-the-scenes facts).

Batch 13 (player): filmReel («بكرة الفيلم»: the frame under the finger from AVFoundation when the container allows it — MP4 / MOV / HLS;
mkv and other containers keep the time bubble, 10-second ticks and the finer scrub when the finger moves away from the bar — mpv has
no second decoder for thumbnails here), subtitleDelayPerTitle, subtitleEncodingFix (auto / UTF-8 / Windows-1256 in the tools),
subtitleFromFile (switch), perfMeter (frames per second and memory), Anime4K light and strong (the tablet's shader files, bundled)
plus a sharp scaler, headphone surround (mpv af: extrastereo + crossfeed, as on the tablet).

Batch 14 (plugins): plugin repositories with JavaScript scrapers run in JavaScriptCore, with the tablet's own shims (timers, fetch,
AbortController, atob/btoa, URL, crypto.subtle and CryptoJS over CommonCrypto, TextEncoder, require) taken from JsBindings.kt, and
the real cheerio (cheerio/slim bundled with esbuild) for require('cheerio'). Results appear as source groups; four scrapers at a
time; repositories refresh every six hours. Not on iOS: RSA / ECDSA signing (as in the earlier iPhone build), WebAssembly bridge.

Batch 15 (sources and title page): smartSource (rules page, ranking, the best source plays after a cancellable two-second wait),
stream badge packs (the tablet's JSON packs: regex filters with pictures or coloured tags on each source; size badge switch),
title-page section toggles («صفحة العمل»), compareTitles, media hub logos and videos (YouTube), animeThemes (AnimeThemes.moe
openings / endings played in Mawj's player), top10Rank (classic home only, as on the tablet where the stage hides it).
openingPreview: the title page already draws the row's picture, name and story at once while the page loads — done without a switch.
posterMotion: Android-only on the tablet (off under the stage) — n/a.

Batch 16: Stalker portals in «البث المباشر» (handshake, genres, ordered channel pages, two-day guide, a link made per channel when it
plays; Keychain), public Trakt lists as folder sources (by link, id, search or the popular lists; sort), «العالم» in «قريباً»
(TVmaze schedules of the coming week for US / GB / KR / JP and web, same exclusions as the tablet), «السلاسل» (series universes
and anime franchises, watch order, optional parts marked), membershipCard, profileCover, taste bento «خريطة العالم» and
«توأم الذوق» (Gemini), tasteActorDetail.
Also batch 16: openingSound (the tablet's opening recording as m4a), mawjSoundVolume («الأصوات والتوهج»), glowLevel (none / soft /
strong on the ambient glow), passTilt (the membership card turns with the device).
Batches 13, 14 and 15 above shipped in one commit (4518014, run 48167594517).
