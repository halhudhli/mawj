import Foundation
import Observation
import SwiftUI

/// Every Mawj addition can be switched off (Settings → ميزات موج).
enum Feature: String, CaseIterable, Identifiable {
    case mawjStage, mawjWorlds, worldVideo, worldStill, themeByTime, animatedIcons, glass
    case haptics, rememberSource, bestSource, autoNext, resumePrompt, hardwareDecode
    case arabicSubtitlesFirst, crashReader, continueWatching, syncAccount
    case skipIntro, stallGuard, topTen, becauseWatched, tmdbExtras, trakt
    case studioPages, searchSuggestions, userLists, themeStudio, remote
    // «أفكار موج»
    case abLoop, sleepTimer, screenshot, nightAudio, pictureColors, bookmarks, rateAfter
    case episodeMap, finishPlan, whereToWatch, mediaGallery, shareCard, countdown, calendar
    case pickWheel, timeBudget, tierList, unfinished, monthChallenge, yearInMawj, badges
    case seasonalThemes, completedStamp, newEpisodeAlerts, eveningPick, memories
    // Tablet parity
    case personPage, actorProgress, actorStartHere, actorMarathon, actorPhotosYears, actorVoiceRoles
    case personalNotes, watchedOutside, heroTrailer
    case companion, trivia, soundtrack, filmingLocations, bookVsScreen, endingExplained, characterGuide, parentsGuide, describeSearch
    case whoInScene, episodeQuiz, seriesMemory, filmGrain, moonLoader, swashTitles, sceneArt
    case streamRanking, hideCamReleases, heatmap, diary, franchises, discoveryQueue, guessGame, heroTilt, timeTint, animeSection
    // Tablet parity, batch 6
    case islandsChart
    // Tablet parity, batch 7
    case companionVoice, imageSearch, quoteFinder, subtitleTranslate, previouslyOn, fillerGuide, fillerSkip
    // Tablet parity, batch 8
    case compactStreamInfo, fastDownload, mediaServers
    // Tablet parity, batch 9
    case actorCompare, actorSixDegrees, actorStillQuiz, actorWorldMap, actorFacts, actorBirthday, tasteBento, animeSeason, watchTogether
    // Tablet parity, batch 10
    case shareScene, quotes, gifClip, sceneWallpaper, uiSounds, ambientSea, posterRotate, animatedCatalog, screensaver, ambientGlow
    // Tablet parity, batch 11
    case picturePack, soundPack, youtube, youtubeAdBlock, companyHall
    // Tablet parity, batch 12
    case widgetNext, seriesStatus, releaseReminders, saveImages, trailerFit, arabicTranslate, kidsProfile, kidsTimeLimit, privateMode, secondScreen
    // Tablet parity, batch 13
    case filmReel, subtitleDelayPerTitle, subtitleEncodingFix, subtitleFromFile, perfMeter
    // Tablet parity, batch 14
    case plugins
    // Tablet parity, batch 15
    case smartSource, compareTitles, animeThemes, top10Rank
    // Tablet parity, batch 16
    case membershipCard, profileCover, tasteActorDetail, openingSound, passTilt

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mawjStage: "واجهة موج الجديدة"
        case .mawjWorlds: "عوالم موج"
        case .worldVideo: "خلفية فيديو"
        case .worldStill: "خلفية ثابتة"
        case .themeByTime: "الثيم حسب الوقت"
        case .animatedIcons: "أيقونات متحركة"
        case .glass: "الزجاج السائل"
        case .haptics: "اهتزاز خفيف عند اللمس"
        case .rememberSource: "تذكّر المصدر لكل عمل"
        case .bestSource: "اختيار أفضل مصدر تلقائياً"
        case .autoNext: "تشغيل الحلقة التالية"
        case .resumePrompt: "سؤال الاستكمال"
        case .hardwareDecode: "فك الترميز بالعتاد"
        case .arabicSubtitlesFirst: "الترجمة العربية أولاً"
        case .crashReader: "قارئ الأعطال"
        case .continueWatching: "متابعة المشاهدة"
        case .syncAccount: "مزامنة الحساب"
        case .skipIntro: "تخطّي المقدمة والختام"
        case .stallGuard: "منع تعليق الفيديو"
        case .topTen: "أفضل ١٠ بالأرقام"
        case .becauseWatched: "لأنه تمت مشاهدة…"
        case .tmdbExtras: "تفاصيل TMDB"
        case .trakt: "تسجيل المشاهدة في Trakt"
        case .studioPages: "صفحات الشبكات والاستوديوهات"
        case .searchSuggestions: "اقتراحات البحث"
        case .userLists: "القوائم الخاصة"
        case .themeStudio: "استوديو الألوان"
        case .remote: "التحكم عن بعد"
        case .abLoop: "تكرار مقطع A-B"
        case .sleepTimer: "مؤقت النوم"
        case .screenshot: "لقطة شاشة"
        case .nightAudio: "توضيح الحوار والصوت الليلي"
        case .pictureColors: "ألوان الصورة"
        case .bookmarks: "علامات داخل الحلقة"
        case .rateAfter: "التقييم بعد المشاهدة"
        case .episodeMap: "خريطة تقييم الحلقات"
        case .finishPlan: "الوقت المتبقي وخطة الإنهاء"
        case .whereToWatch: "أين يُعرض رسمياً؟"
        case .mediaGallery: "الوسائط"
        case .shareCard: "بطاقة المشاركة"
        case .countdown: "العد التنازلي للحلقات"
        case .calendar: "الإضافة إلى التقويم"
        case .pickWheel: "عجلة الاختيار"
        case .timeBudget: "كم عندي وقت؟"
        case .tierList: "ترتيبي الخاص"
        case .unfinished: "ما بدأته ولم يكتمل"
        case .monthChallenge: "تحدي الشهر"
        case .yearInMawj: "السنة في موج"
        case .badges: "الأوسمة"
        case .seasonalThemes: "ثيمات المواسم"
        case .completedStamp: "ختم موج للمكتمل"
        case .newEpisodeAlerts: "تنبيه الحلقات الجديدة"
        case .eveningPick: "اقتراح المساء"
        case .memories: "ذكريات المشاهدة"
        case .personPage: "صفحة الممثل بتصميم موج"
        case .actorProgress: "تقدّم المشاهدة في أعمال الممثل"
        case .actorStartHere: "من أين أبدأ؟"
        case .actorMarathon: "ماراثون الممثل"
        case .actorPhotosYears: "صوره عبر السنين"
        case .actorVoiceRoles: "الأدوار الصوتية"
        case .personalNotes: "ملاحظاتي"
        case .watchedOutside: "شاهدته خارج موج"
        case .heroTrailer: "إعلان الواجهة"
        case .companion: "رفيق موج"
        case .trivia: "هل تعلم؟"
        case .soundtrack: "الموسيقى التصويرية"
        case .filmingLocations: "مواقع التصوير"
        case .bookVsScreen: "بين الرواية والشاشة"
        case .endingExplained: "شرح النهاية"
        case .characterGuide: "دليل الشخصيات بدون حرق"
        case .parentsGuide: "دليل المحتوى للأهل"
        case .describeSearch: "البحث بالوصف"
        case .whoInScene: "من في المشهد؟"
        case .episodeQuiz: "اختبار الحلقة"
        case .seriesMemory: "ذاكرة إعدادات كل مسلسل"
        case .filmGrain: "ملمس الفيلم"
        case .moonLoader: "التحميل بأطوار القمر"
        case .swashTitles: "اسم العمل بخط الشعار"
        case .sceneArt: "رسومات الصفحات الفارغة"
        case .streamRanking: "ترتيب المصادر حسب الجودة"
        case .hideCamReleases: "إخفاء نسخ الكام"
        case .heatmap: "خريطة المشاهدة"
        case .diary: "مذكراتي"
        case .franchises: "السلاسل"
        case .discoveryQueue: "طابور الاستكشاف"
        case .guessGame: "لعبة «خمّن العمل»"
        case .heroTilt: "خلفية الرئيسية تتحرك مع الميلان"
        case .timeTint: "ألوان حسب الوقت"
        case .animeSection: "قسم الأنمي"
        case .islandsChart: "الجزر خريطة بحرية"
        case .companionVoice: "التحدث مع الرفيق"
        case .imageSearch: "البحث بصورة"
        case .quoteFinder: "أين قيلت هذه العبارة؟"
        case .subtitleTranslate: "ترجمة الترجمة للعربي"
        case .previouslyOn: "سابقًا في…"
        case .fillerGuide: "دليل الحلقات الحشو"
        case .fillerSkip: "تخطّي الحشو تلقائياً"
        case .compactStreamInfo: "عرض مختصر لبيانات المصدر"
        case .fastDownload: "تحميل متعدد الاتصالات"
        case .mediaServers: "خوادم الوسائط"
        case .actorCompare: "قارن ممثلين"
        case .actorSixDegrees: "لعبة الدرجات الست"
        case .actorStillQuiz: "من أي عمل هذه اللقطة؟"
        case .actorWorldMap: "مسيرته حول العالم"
        case .actorFacts: "حقائق سريعة عن الممثل"
        case .actorBirthday: "تذكير بعيد ميلاد الممثل"
        case .tasteBento: "لوحة الذوق (Bento)"
        case .animeSeason: "تقويم الأنمي الموسمي"
        case .watchTogether: "ماذا نشاهد معاً؟"
        case .shareScene: "شارك المشهد مع الترجمة"
        case .quotes: "العبارات المحفوظة"
        case .gifClip: "مقطع متحرك"
        case .sceneWallpaper: "خلفية من المشهد"
        case .uiSounds: "أصوات التنقل"
        case .ambientSea: "بحر هادئ في الخلفية"
        case .posterRotate: "تبديل البوسترات"
        case .animatedCatalog: "الكتالوج المتحرك"
        case .screensaver: "شاشة التوقف"
        case .ambientGlow: "إضاءة حول الفيديو"
        case .picturePack: "تحسين الصورة في المشغّل"
        case .soundPack: "تحسين الصوت في المشغّل"
        case .youtube: "يوتيوب"
        case .youtubeAdBlock: "حجب إعلانات يوتيوب"
        case .companyHall: "قاعة العرض لصفحة الشركة"
        case .widgetNext: "أداة الحلقة القادمة"
        case .seriesStatus: "حالة المسلسلات"
        case .releaseReminders: "«نبهني لما ينزل» والممثلون المتابَعون"
        case .saveImages: "حفظ صور العمل"
        case .trailerFit: "الإعلان كاملاً دون قص"
        case .arabicTranslate: "القصة والسيرة بالعربية"
        case .kidsProfile: "ملف الأطفال"
        case .kidsTimeLimit: "حد المشاهدة اليومي للأطفال"
        case .privateMode: "الوضع الخاص"
        case .secondScreen: "الشاشة الثانية"
        case .filmReel: "بكرة الفيلم"
        case .subtitleDelayPerTitle: "توقيت الترجمة لكل عمل"
        case .subtitleEncodingFix: "ترميز الترجمة"
        case .subtitleFromFile: "ترجمة من ملف"
        case .perfMeter: "مقياس الأداء"
        case .plugins: "الإضافات البرمجية"
        case .smartSource: "المصدر الذكي"
        case .compareTitles: "قارن بين عملين"
        case .animeThemes: "شارات الأنمي"
        case .top10Rank: "أفضل 10"
        case .membershipCard: "بطاقة عضوية موج"
        case .profileCover: "غلاف الملف"
        case .tasteActorDetail: "تفاصيل الممثل من لوحة الذوق"
        case .openingSound: "صوت الافتتاح"
        case .passTilt: "ميلان البطاقة"
        }
    }

    var detail: String {
        switch self {
        case .mawjStage: "مسرح الصفحات وخط الأفق والشريط الرفيع وشكل المشغّل، كما في نسخة التابلت."
        case .mawjWorlds: "مشهد العالم المختار مرسوم خلف الصفحات."
        case .worldVideo: "يُعرض فيديو العالم خلف الصفحات حين يتوفر (البحر حالياً)."
        case .worldStill: "يتوقف المشهد المرسوم عن الحركة لتوفير البطارية."
        case .themeByTime: "يتحول إلى «الفجر» نهاراً ويعود إلى العالم المختار ليلاً."
        case .animatedIcons: "تتحرك الأيقونات مرة واحدة عند اللمس."
        case .glass: "أزرار وألواح زجاجية شفافة."
        case .haptics: "نقرة خفيفة عند الأزرار المهمة."
        case .rememberSource: "يُعاد تشغيل آخر مصدر اختير للعمل عند المتابعة."
        case .bestSource: "يُقترح أفضل مصدر في أعلى القائمة."
        case .autoNext: "تبدأ الحلقة التالية من المصدر نفسه بعد انتهاء الحلقة."
        case .resumePrompt: "يُسأل عن الاستكمال أو البدء من جديد."
        case .hardwareDecode: "أخف على البطارية؛ يُطفأ إذا ظهرت مشكلة في عرض فيديو."
        case .arabicSubtitlesFirst: "تُختار الترجمة العربية تلقائياً حين تتوفر."
        case .crashReader: "تُحفظ تقارير الأعطال لقراءتها لاحقاً من «متقدم»."
        case .continueWatching: "صف «متابعة المشاهدة» في الرئيسية."
        case .syncAccount: "يُرسل التقدم إلى حساب نوفيو ويُستقبل منه."
        case .skipIntro: "زر لتخطّي المقدمة والملخص، والانتقال للحلقة التالية عند الختام."
        case .stallGuard: "إذا طال تحميل المصدر يُقترح مصدر آخر."
        case .topTen: "صف «الأعلى الآن» بأرقام كبيرة في الرئيسية."
        case .becauseWatched: "اقتراحات مبنية على آخر عمل شوهد."
        case .tmdbExtras: "صور الممثلين والتقييم والإعلان والأعمال المشابهة."
        case .trakt: "يُسجَّل ما يُشاهد في حساب Trakt عند ربطه."
        case .studioPages: "يفتح اسم الشبكة أو الاستوديو صفحة بأعماله."
        case .searchSuggestions: "تظهر أسماء مقترحة أثناء الكتابة في البحث."
        case .userLists: "قوائم بأسماء مختارة في المكتبة، يُضاف إليها من صفحة العمل."
        case .themeStudio: "لون مميز مختار يحل محل لون العالم."
        case .remote: "التحكم بموج على الشاشة أو التابلت، وإرسال المصدر إليها."
        case .abLoop: "يُعاد مقطع محدد بين نقطتين حتى يُلغى."
        case .sleepTimer: "يتوقف التشغيل بعد مدة مختارة أو عند نهاية الحلقة."
        case .screenshot: "تُلتقط صورة من المشهد للحفظ أو المشاركة."
        case .nightAudio: "يرفع وضوح الحوار، ويخفف الأصوات العالية ليلاً."
        case .pictureColors: "السطوع والتباين والتشبع وجاما أثناء المشاهدة."
        case .bookmarks: "تُحفظ لحظات داخل الحلقة للعودة إليها."
        case .rateAfter: "يُطلب تقييم العمل بأطوار القمر بعد انتهائه."
        case .episodeMap: "تقييم كل حلقة في كل موسم بالألوان."
        case .finishPlan: "عدد الحلقات المتبقية ووقتها وموعد الانتهاء."
        case .whereToWatch: "المنصات الرسمية التي تعرض العمل في السعودية."
        case .mediaGallery: "خلفيات وملصقات العمل، وحفظها."
        case .shareCard: "بطاقة بصورة العمل وتقييمه للمشاركة."
        case .countdown: "تذكرة بموعد الحلقة القادمة، وصفحة «قريباً» في المكتبة."
        case .calendar: "يُضاف موعد الحلقة القادمة إلى تقويم الجهاز."
        case .pickWheel: "عجلة تختار عملاً من القائمة عند الحيرة."
        case .timeBudget: "أفلام تناسب الوقت المتاح."
        case .tierList: "ترتيب الأعمال في درجات من S إلى D."
        case .unfinished: "الأعمال المتوقفة منذ أكثر من أسبوع في «حسابي»."
        case .monthChallenge: "هدف شهري لعدد المشاهدات مع حلقة تقدّم."
        case .yearInMawj: "ملخص السنة: الساعات والأنواع والعمل الأكثر مشاهدة."
        case .badges: "أوسمة تُفتح مع المشاهدة."
        case .seasonalThemes: "ألوان رمضان والعيدين واليوم الوطني ويوم التأسيس في أيامها."
        case .completedStamp: "ختم موج على ملصق الفيلم المكتمل."
        case .newEpisodeAlerts: "تنبيه في يوم نزول حلقة جديدة لمسلسل في القائمة."
        case .eveningPick: "اقتراح عمل من القائمة كل مساء."
        case .memories: "تذكير بما شوهد في اليوم نفسه من سنة سابقة."
        case .personPage: "صورة كاملة كبيرة، اشتهر بـ، والأعمال بترتيب وفلتر تقييم، والأفلام والمسلسلات منفصلة."
        case .actorProgress: "في صفحة الممثل: دائرة بعدد ما شوهد من أعماله."
        case .actorStartHere: "ثلاثة اختيارات من أعمال الممثل غير المشاهَدة: الأعلى تقييماً، والأشهر، وجوهرة مخفية."
        case .actorMarathon: "أفضل أعماله غير المشاهَدة مرتبة زمنياً، مع إضافتها كلها إلى المكتبة بضغطة."
        case .actorPhotosYears: "صور الممثل مرتبة من بداياته إلى اليوم."
        case .actorVoiceRoles: "قسم للأعمال التي أدّى فيها الممثل بصوته."
        case .personalNotes: "ملاحظة خاصة لكل عمل لا يراها غيرك."
        case .watchedOutside: "تسجيل ما شوهد في السينما أو على منصة أخرى ليكتمل السجل."
        case .heroTrailer: "يعمل إعلان العمل بلا صوت خلف «مدّ الليلة» بعد ثوانٍ."
        case .companion: "في صفحة العمل: سؤال عن العمل بلا حرق، عبر Gemini."
        case .trivia: "معلومات من خلف الكواليس عن العمل بلا حرق (عبر Gemini)."
        case .soundtrack: "أغاني العمل ومتى تُسمع، مع فتحها في أنغامي أو سبوتيفاي أو يوتيوب (عبر Gemini)."
        case .filmingLocations: "الأماكن الحقيقية التي صُوّر فيها العمل، وكل موقع يُفتح على الخريطة (عبر Gemini)."
        case .bookVsScreen: "إن كان العمل مقتبساً من كتاب: أهم الفروق بينهما، بعد تنبيه الحرق (عبر Gemini)."
        case .endingExplained: "شرح نهاية العمل ومعناها، ويُطلب تأكيد قبل عرض الحرق."
        case .characterGuide: "الشخصيات الرئيسية ومن يؤديها، حتى الحلقة التي تمت مشاهدتها فقط."
        case .parentsGuide: "التصنيف العمري ومستوى العنف والألفاظ والمشاهد غير اللائقة قبل المشاهدة."
        case .describeSearch: "يُكتب وصف العمل (مثل «رجل عالق في المريخ») فيظهر العمل."
        case .whoInScene: "من أدوات المشغّل: تُلتقط الصورة الحالية ويُتعرَّف على الممثلين الظاهرين فيها وشخصياتهم (عبر Gemini)."
        case .episodeQuiz: "من أدوات المشغّل: ثلاثة أسئلة خفيفة عن الحلقة التي انتهت (عبر Gemini)."
        case .seriesMemory: "لغة الصوت والترجمة وسرعة التشغيل تُحفظ لكل مسلسل وتُطبَّق تلقائياً في حلقاته."
        case .filmGrain: "حبيبات ثابتة خفيفة جداً فوق الخلفية."
        case .moonLoader: "علامة التحميل قمر يمر من هلال إلى بدر بدل الدائرة الدوّارة."
        case .swashTitles: "الاسم العربي في صفحة العمل بخط الشعار."
        case .sceneArt: "قارب للقوائم الفارغة، ومنارة لانقطاع الاتصال، وشبكة فارغة للبحث بلا نتائج."
        case .streamRanking: "الجاهز على خدمة التخزين أولاً، ثم الدقة الأعلى والنسخ النظيفة."
        case .hideCamReleases: "تُشال نسخ CAM وTS المصوّرة من السينما."
        case .heatmap: "مربعات آخر ستة أشهر في «حسابي»، وكلما زادت المشاهدة صار المربع أغمق."
        case .diary: "كل المشاهدات بالتاريخ مع التقييم والملاحظة، بشكل دفتر ربان."
        case .franchises: "أجزاء الفيلم بترتيب المشاهدة مع علامة على ما تمت مشاهدته."
        case .discoveryQueue: "كروت تُسحب يميناً للإعجاب ويساراً للتخطي، والمعجَب به يُحفظ في «قائمتي»."
        case .guessGame: "تظهر لقطة مموّهة من عمل تمت مشاهدته، ويُختار اسمه من أربعة خيارات."
        case .heroTilt: "تتحرك الصورة الكبيرة في الأعلى قليلاً مع ميلان الجهاز."
        case .timeTint: "تدفأ الإضاءة أعلى الشاشات وقت الغروب وتهدأ ليلاً."
        case .animeSection: "تبويب مستقل لأقسام الأنمي من الإضافات مثل Anime Kitsu."
        case .islandsChart: "بطاقات «الجزر» على شكل جزر، مع طرق بحرية ووردة بوصلة."
        case .companionVoice: "سؤال الرفيق بالصوت، وتُقرأ الإجابة بصوت مسموع."
        case .imageSearch: "تُختار صورة أو لقطة شاشة، فيتعرّف رفيق موج على العمل ويعرضه."
        case .quoteFinder: "تُكتب عبارة من عمل، فيُحدَّد الموسم والحلقة والدقيقة التي قيلت فيها تقريباً."
        case .subtitleTranslate: "زر في أدوات المشغّل يترجم الترجمة الإنجليزية (أو غيرها) للعربية بنفس التوقيت، وتُحفظ للمرة القادمة."
        case .previouslyOn: "عند العودة إلى مسلسل بعد انقطاع، يُعرض قبل الحلقة ملخص قصير للحلقة السابقة دون كشف للأحداث."
        case .fillerGuide: "في الأنمي الطويل تظهر شارة «حشو» أو «مختلط» بجانب رقم الحلقة."
        case .fillerSkip: "عند الانتقال إلى الحلقة التالية تُتخطّى حلقات الحشو وتُشغَّل أول حلقة من القصة الأصلية."
        case .compactStreamInfo: "تختصر بطاقة المصدر في أربعة أسطر: الدقة، والصورة، والصوت، والحجم. عند الإيقاف يظهر نص الإضافة كاملاً."
        case .fastDownload: "يُقسَّم الملف الكبير إلى ثمانية أجزاء تُحمَّل معاً ثم تُجمع، فيتضاعف التحميل من الخدمات التي تسمح بذلك."
        case .mediaServers: "مصادر من خوادم Jellyfin وEmby في قائمة المصادر، وتصفّح مكتباتها."
        case .actorCompare: "مقارنة الممثل بآخر: عدد الأعمال والتقييم وسنوات المسيرة والأعمال التي جمعتهما."
        case .actorSixDegrees: "أقصر طريق بين ممثلَين عبر الأعمال المشتركة."
        case .actorStillQuiz: "لعبة: تظهر لقطة من أعمال الممثل ويُخمَّن العمل من ثلاثة خيارات."
        case .actorWorldMap: "الدول التي صُنعت فيها أشهر أعمال الممثل."
        case .actorFacts: "معلومات موثوقة عن مسيرته (عبر Gemini)."
        case .actorBirthday: "تنبيه في يوم ميلاده مع اقتراح عمل من أعماله."
        case .tasteBento: "في «حسابي»: اللقب، وساعة المشاهدة، والأنواع، ومزاج كل شهر، والممثلون الأكثر حضوراً، مع المشاركة."
        case .animeSeason: "أنميات الموسم الحالي مرتبة بأيام العرض وأوقاتها بتوقيت الجهاز (من AniList)."
        case .watchTogether: "تُختار الملفات الحاضرة فتظهر الأعمال المشتركة في قوائمهم ولم يشاهدها أحد."
        case .shareScene: "بطاقة فيها لقطة المشهد وسطر الترجمة واسم العمل، جاهزة للمشاركة."
        case .quotes: "من أدوات المشغّل تُحفظ عبارة الترجمة الظاهرة، وتُجمع في صفحة العمل وتُشارك كبطاقة."
        case .gifClip: "من أدوات المشغّل يُسجَّل مقطع متحرك (GIF) مدته أربع ثوانٍ ويُحفظ في الصور."
        case .sceneWallpaper: "من أدوات المشغّل تُحفظ اللقطة في الصور لتُعيَّن خلفيةً للجهاز (لا يسمح iOS للتطبيقات بتعيين الخلفية مباشرة)."
        case .uiSounds: "موجة قصيرة عند فتح الصفحات، وانسحاب الماء عند الرجوع، ولمعة عند الإضافة."
        case .ambientSea: "صوت بحر خافت في الصفحة الرئيسية، يتوقف عند التشغيل."
        case .posterRotate: "إذا كان للعمل أكثر من بوستر تتناوب بهدوء، العربية أولاً ثم غيرها."
        case .animatedCatalog: "بطاقات المنصات والشبكات تعبرها لمعة خفيفة."
        case .screensaver: "بعد ثلاث دقائق دون استخدام: خلفيات الأعمال تتحرك ببطء مع الساعة، وأي لمسة تُعيد التطبيق."
        case .ambientGlow: "وهج خفيف على أطراف الشاشة بألوان المشهد."
        case .picturePack: "في أدوات المشغّل: نعومة الحركة (مطابقة سرعة الشاشة)، وإزالة التكتل، وتحسين الدقة (حدّة للأفلام، وAnime4K للأنمي)."
        case .soundPack: "في أدوات المشغّل: توحيد مستوى الصوت، وصوت محيطي للسماعات، وتعويض تأخير السماعات اللاسلكية لكل سماعة."
        case .youtube: "قاعة في «حسابي» تفتح يوتيوب داخل التطبيق."
        case .youtubeAdBlock: "في صفحة يوتيوب داخل موج: تُحجب طلبات الإعلانات وتُخفى بطاقاتها."
        case .companyHall: "صفحة شركة الإنتاج كقاعة سينما: شاشة وستائر وشريط فيلم للعصور والأعمال الأيقونية."
        case .widgetNext: "أداة على الشاشة الرئيسية تعرض أقرب حلقة قادمة من مسلسلات القائمة."
        case .seriesStatus: "تنبيه حين يُجدَّد مسلسل في القائمة أو يُلغى أو ينتهي، وقبل حلقته الأخيرة."
        case .releaseReminders: "تنبيه يوم نزول فيلم لم يُعرض بعد، وعند إعلان عمل جديد لممثل متابَع."
        case .saveImages: "في «الوسائط» بصفحة العمل: ضغطة مطوّلة على الصورة تحفظها في الصور."
        case .trailerFit: "يُعرض إعلان الواجهة كاملاً بدل قصه ليملأ المسرح."
        case .arabicTranslate: "القصة والسيرة غير العربية تُترجم إلى العربية (عبر Gemini)، مع زر للنص الأصلي."
        case .kidsProfile: "وضع الأطفال برمز سري: الأعمال غير المناسبة لعمرهم تُغطّى حتى يُدخل الرمز."
        case .kidsTimeLimit: "في وضع الأطفال يتوقف المشغّل عند انتهاء الحد اليومي."
        case .privateMode: "يُظهر خيار «الوضع الخاص» في «حسابي»: لا يُحفظ شيء ولا يُرسل أثناء تشغيله."
        case .secondScreen: "قاعة تعرض ما يُشاهَد على الشاشة المرتبطة: الصورة والحلقة وأبطالها ومعلومات من خلف الكواليس."
        case .filmReel: "أثناء السحب على شريط الوقت: صورة اللحظة (حين يسمح نوع الملف)، وعلامات كل عشر ثوانٍ، وسحب أدق بإبعاد الإصبع عن الشريط."
        case .subtitleDelayPerTitle: "تعديل توقيت الترجمة يُحفظ للمسلسل كله (وللفيلم) ويعود في المرة القادمة."
        case .subtitleEncodingFix: "نص الترجمة يُقرأ بقاعدة واحدة (UTF-8 كما هو، والعربي بترميز Windows-1256 يُصلَح)، مع اختيار يدوي في أدوات المشغّل."
        case .subtitleFromFile: "من أدوات المشغّل: تحميل ملف ترجمة من الجهاز أو من «الملفات»."
        case .perfMeter: "مقياس صغير في الزاوية: الإطارات في الثانية والذاكرة، لمعرفة مصدر البطء."
        case .plugins: "أدوات المصادر من مستودعات الإضافات البرمجية (JavaScript) تعمل داخل الجهاز وتظهر في قائمة المصادر."
        case .smartSource: "قواعد لترتيب المصادر (الجودة والحجم والكلمات والترجمة العربية) ويبدأ التشغيل بأفضلها مباشرة. تُضبط من الإعدادات ← المصدر الذكي."
        case .compareTitles: "في صفحة العمل: مقارنة عملين جنباً إلى جنب (السنة والتقييم والمدة والميزانية والإيرادات والبطولة)."
        case .animeThemes: "في «الوسائط» لصفحة الأنمي: شارات البداية والنهاية من AnimeThemes تُشغَّل في مشغّل موج."
        case .top10Rank: "في الشكل الكلاسيكي للرئيسية: صفوف الأكثر شهرة والرائج تعرض أول عشرة بأرقام كبيرة."
        case .membershipCard: "أعلى «حسابي»: بطاقة عضوية برقم ودرجة وساعات المشاهدة منذ أول مشاهدة."
        case .profileCover: "غلاف عريض لـ«حسابي» من خلفيات ما شوهد (يتغير بلمسة) مع الصورة والأرقام وصفوف «قوائمي»."
        case .tasteActorDetail: "في «لوحة الذوق»: لمس الممثل يعرض الأعمال التي شوهد فيها من السجل."
        case .openingSound: "صوت بحر قصير عند فتح موج."
        case .passTilt: "بطاقة العضوية تميل قليلاً مع ميلان الجهاز."
        }
    }

    var defaultOn: Bool {
        switch self {
        case .worldStill, .themeByTime, .newEpisodeAlerts, .eveningPick, .memories, .heroTrailer: false
        case .uiSounds, .ambientSea, .posterRotate, .screensaver, .ambientGlow: false
        case .perfMeter, .openingSound: false
        default: true
        }
    }

    enum Section: String, CaseIterable {
        case look = "المظهر", playback = "التشغيل", title = "صفحة العمل", discover = "الاكتشاف و«حسابي»", alerts = "التنبيهات", other = "أخرى"
    }

    var section: Section {
        switch self {
        case .mawjStage, .mawjWorlds, .worldVideo, .worldStill, .themeByTime, .animatedIcons, .glass, .haptics: .look
        case .rememberSource, .bestSource, .autoNext, .resumePrompt, .hardwareDecode, .arabicSubtitlesFirst, .skipIntro, .stallGuard: .playback
        case .themeStudio: .look
        case .crashReader, .continueWatching, .syncAccount, .topTen, .becauseWatched, .tmdbExtras, .trakt,
             .studioPages, .searchSuggestions, .userLists, .remote: .other
        case .abLoop, .sleepTimer, .screenshot, .nightAudio, .pictureColors, .bookmarks, .rateAfter: .playback
        case .episodeMap, .finishPlan, .whereToWatch, .mediaGallery, .shareCard, .countdown, .calendar: .title
        case .pickWheel, .timeBudget, .tierList, .unfinished, .monthChallenge, .yearInMawj, .badges: .discover
        case .seasonalThemes, .completedStamp: .look
        case .newEpisodeAlerts, .eveningPick, .memories: .alerts
        case .personPage, .actorProgress, .actorStartHere, .actorMarathon, .actorPhotosYears, .actorVoiceRoles: .discover
        case .personalNotes, .watchedOutside: .title
        case .heroTrailer: .look
        case .companion, .trivia, .soundtrack, .filmingLocations, .bookVsScreen, .endingExplained, .characterGuide, .parentsGuide: .title
        case .describeSearch: .discover
        case .whoInScene, .episodeQuiz, .seriesMemory: .playback
        case .filmGrain, .moonLoader, .swashTitles, .sceneArt: .look
        case .streamRanking, .hideCamReleases: .playback
        case .heatmap, .diary: .discover
        case .franchises: .title
        case .discoveryQueue, .guessGame: .discover
        case .heroTilt, .timeTint: .look
        case .animeSection: .other
        case .islandsChart: .look
        case .companionVoice, .previouslyOn: .title
        case .imageSearch, .quoteFinder: .discover
        case .subtitleTranslate, .fillerGuide, .fillerSkip: .playback
        case .compactStreamInfo, .fastDownload, .mediaServers: .playback
        case .actorCompare, .actorSixDegrees, .actorStillQuiz, .actorWorldMap, .actorFacts, .actorBirthday, .tasteBento, .animeSeason, .watchTogether: .discover
        case .shareScene, .quotes, .gifClip, .sceneWallpaper, .ambientGlow: .playback
        case .uiSounds, .ambientSea, .posterRotate, .animatedCatalog, .screensaver: .look
        case .picturePack, .soundPack: .playback
        case .youtube, .youtubeAdBlock: .discover
        case .companyHall: .title
        case .widgetNext, .seriesStatus, .releaseReminders: .alerts
        case .saveImages, .arabicTranslate: .title
        case .trailerFit: .look
        case .kidsProfile, .kidsTimeLimit, .privateMode: .other
        case .secondScreen: .discover
        case .filmReel, .subtitleDelayPerTitle, .subtitleEncodingFix, .subtitleFromFile: .playback
        case .perfMeter: .other
        case .plugins, .smartSource: .playback
        case .compareTitles, .animeThemes: .title
        case .top10Rank: .look
        case .membershipCard, .profileCover, .tasteActorDetail, .passTilt: .discover
        case .openingSound: .look
        }
    }
}

enum LayoutMode: String, CaseIterable, Identifiable {
    case auto, phone, pad
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: "تلقائي"
        case .phone: "آيفون"
        case .pad: "آيباد"
        }
    }
}

/// Everything the app keeps on the device: addons, positions, settings. Small and local.
@MainActor
@Observable
final class Store {
    static let defaultAddons = [
        "https://v3-cinemeta.strem.io/manifest.json",
        "https://opensubtitles-v3.strem.io/manifest.json",
    ]

    @ObservationIgnored private let d = UserDefaults.standard

    var addonUrls: [String] { didSet { d.set(addonUrls, forKey: "addons") } }
    var progress: [Progress] = []
    var world: MawjWorld { didSet { d.set(world.rawValue, forKey: "world") } }
    var layout: LayoutMode { didSet { d.set(layout.rawValue, forKey: "layout") } }
    var preferredSubtitle: String { didSet { d.set(preferredSubtitle, forKey: "subLang") } }
    var preferredAudio: String { didSet { d.set(preferredAudio, forKey: "audioLang") } }
    var subtitleSize: Double { didSet { d.set(subtitleSize, forKey: "subSize") } }
    private var features: [String: Bool]
    private var watched: Set<String>
    /// «قائمتي»: titles saved for later, newest first.
    var library: [MetaPreview] = []

    /// Bumped when the addon list changes, so pages reload.
    var catalogVersion = 0

    /// «الوضع الخاص»: nothing is saved or sent while it is on.
    var privateMode: Bool = UserDefaults.standard.bool(forKey: "privateMode") { didSet { d.set(privateMode, forKey: "privateMode") } }
    /// «وضع الأطفال» with a daily limit in minutes.
    var kidsMode: Bool = UserDefaults.standard.bool(forKey: "kidsMode") { didSet { d.set(kidsMode, forKey: "kidsMode") } }
    /// The kids profile's code (four digits); turning the mode off asks for it.
    var kidsPin: String = UserDefaults.standard.string(forKey: "kidsPin") ?? "" { didSet { d.set(kidsPin, forKey: "kidsPin") } }
    /// Titles opened with the code while the kids profile is on (until the app closes).
    @ObservationIgnored var kidsUnlocked: Set<String> = []
    /// «الممثلون المتابَعون»: TMDB person ids with their names.
    var followedPeople: [String: String] = (UserDefaults.standard.dictionary(forKey: "followedPeople") as? [String: String]) ?? [:] { didSet { d.set(followedPeople, forKey: "followedPeople") } }
    var kidsLimit: Int = (UserDefaults.standard.object(forKey: "kidsLimit") as? Int) ?? 90 { didSet { d.set(kidsLimit, forKey: "kidsLimit") } }
    /// «استوديو الألوان»: an accent (0xRRGGBB) that replaces the world's; 0 keeps the world's own.
    var customAccent: Int = UserDefaults.standard.integer(forKey: "customAccent") { didSet { d.set(customAccent, forKey: "customAccent") } }
    /// «القوائم الخاصة».
    var lists: [UserList] = [] { didSet { if let data = try? JSONEncoder().encode(lists) { d.set(data, forKey: "userLists") } } }
    private(set) var watchedToday: Int = 0
    /// Every finished film or episode with its date (for «السنة في موج», the badges and memories).
    var history: [WatchLog] = [] { didSet { if let data = try? JSONEncoder().encode(history) { d.set(data, forKey: "watchLog") } } }
    /// «التقييم بعد المشاهدة»: a title's rating out of 10.
    var ratings: [String: Int] = [:] { didSet { d.set(ratings, forKey: "ratings") } }
    /// «ملاحظاتي»: a private note per title.
    var notes: [String: String] = [:] { didSet { d.set(notes, forKey: "notes") } }
    /// «ترتيبي الخاص»: a title's tier (S, A, B, C, D).
    var tiers: [String: String] = [:] { didSet { d.set(tiers, forKey: "tiers") } }
    /// The titles placed in a tier, kept so the page can draw them.
    var tierItems: [MetaPreview] = [] { didSet { if let data = try? JSONEncoder().encode(tierItems) { d.set(data, forKey: "tierItems") } } }
    /// «تحدي الشهر»: how many films and episodes this month.
    var monthGoal: Int = (UserDefaults.standard.object(forKey: "monthGoal") as? Int) ?? 20 { didSet { d.set(monthGoal, forKey: "monthGoal") } }
    /// «اقتراح المساء»: the hour it arrives.
    var eveningHour: Int = (UserDefaults.standard.object(forKey: "eveningHour") as? Int) ?? 21 { didSet { d.set(eveningHour, forKey: "eveningHour") } }

    /// «المجموعات»: the tablet's collections (folders of catalogs and TMDB sources).
    var collections: [MawjCollection] = [] { didSet { if let data = try? JSONEncoder().encode(collections) { d.set(data, forKey: "collections") } } }
    /// Told when the collections change here, so the account copy follows.
    @ObservationIgnored var onCollectionsChange: (() -> Void)?

    /// The tab bar's settings (as on the tablet): which tabs show, hiding while scrolling, badges.
    var navShowMovies: Bool = (UserDefaults.standard.object(forKey: "nav.movies") as? Bool) ?? true { didSet { d.set(navShowMovies, forKey: "nav.movies") } }
    var navShowSeries: Bool = (UserDefaults.standard.object(forKey: "nav.series") as? Bool) ?? true { didSet { d.set(navShowSeries, forKey: "nav.series") } }
    var navShowLists: Bool = (UserDefaults.standard.object(forKey: "nav.lists") as? Bool) ?? true { didSet { d.set(navShowLists, forKey: "nav.lists") } }
    var navHideOnScroll: Bool = UserDefaults.standard.bool(forKey: "nav.hideOnScroll") { didSet { d.set(navHideOnScroll, forKey: "nav.hideOnScroll") } }
    var navBadges: Bool = (UserDefaults.standard.object(forKey: "nav.badges") as? Bool) ?? true { didSet { d.set(navBadges, forKey: "nav.badges") } }
    /// «البث المباشر» shows as a tab once a playlist is added (and this is on).
    var liveTvInNav: Bool = (UserDefaults.standard.object(forKey: "live.nav") as? Bool) ?? true { didSet { d.set(liveTvInNav, forKey: "live.nav") } }
    var liveTvHasSource: Bool = UserDefaults.standard.bool(forKey: "live.has") { didSet { d.set(liveTvHasSource, forKey: "live.has") } }

    var watchedCount: Int { watched.count }

    /// Adds watch time (seconds) to today's count.
    func addWatchTime(_ seconds: Double) {
        let day = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        if d.double(forKey: "watchDay") != day { d.set(day, forKey: "watchDay"); d.set(0.0, forKey: "watchSeconds") }
        let total = d.double(forKey: "watchSeconds") + seconds
        d.set(total, forKey: "watchSeconds")
        let minutes = Int(total / 60)
        if minutes != watchedToday { watchedToday = minutes }
    }

    var kidsTimeUp: Bool { kidsMode && feature(.kidsProfile) && feature(.kidsTimeLimit) && watchedToday >= kidsLimit }

    init() {
        addonUrls = (d.stringArray(forKey: "addons")).flatMap { $0.isEmpty ? nil : $0 } ?? Store.defaultAddons
        world = MawjWorld(rawValue: d.string(forKey: "world") ?? "") ?? .sea
        layout = LayoutMode(rawValue: d.string(forKey: "layout") ?? "") ?? .auto
        preferredSubtitle = d.string(forKey: "subLang") ?? "ar"
        preferredAudio = d.string(forKey: "audioLang") ?? ""
        subtitleSize = d.object(forKey: "subSize") as? Double ?? 1.0
        features = (d.dictionary(forKey: "features") as? [String: Bool]) ?? [:]
        watched = Set(d.stringArray(forKey: "watched") ?? [])
        if let data = d.data(forKey: "progress"), let list = try? JSONDecoder().decode([Progress].self, from: data) {
            progress = list
        }
        if let data = d.data(forKey: "library"), let list = try? JSONDecoder().decode([MetaPreview].self, from: data) {
            library = list
        }
        disabledAddons = Set(d.stringArray(forKey: "addonsOff") ?? [])
        if let data = d.data(forKey: "userLists"), let l = try? JSONDecoder().decode([UserList].self, from: data) { lists = l }
        collections = d.data(forKey: "collections").flatMap { try? JSONDecoder().decode([MawjCollection].self, from: $0) } ?? []
        loadIdeas()
    }

    private func loadIdeas() {
        history = d.data(forKey: "watchLog").flatMap { try? JSONDecoder().decode([WatchLog].self, from: $0) } ?? []
        ratings = (d.dictionary(forKey: "ratings") as? [String: Int]) ?? [:]
        notes = (d.dictionary(forKey: "notes") as? [String: String]) ?? [:]
        tiers = (d.dictionary(forKey: "tiers") as? [String: String]) ?? [:]
        tierItems = d.data(forKey: "tierItems").flatMap { try? JSONDecoder().decode([MetaPreview].self, from: $0) } ?? []
        monthGoal = (d.object(forKey: "monthGoal") as? Int) ?? 20
    }

    func setTier(_ m: MetaPreview, _ tier: String?) {
        if let tier { tiers[m.id] = tier; if !tierItems.contains(where: { $0.id == m.id }) { tierItems.insert(m, at: 0) } }
        else { tiers[m.id] = nil; tierItems.removeAll { $0.id == m.id } }
    }

    // MARK: bookmarks inside an episode

    func bookmarks(_ videoId: String) -> [Bookmark] {
        d.data(forKey: "bm:\(videoId)").flatMap { try? JSONDecoder().decode([Bookmark].self, from: $0) } ?? []
    }

    func setBookmarks(_ videoId: String, _ list: [Bookmark]) {
        if list.isEmpty { d.removeObject(forKey: "bm:\(videoId)") }
        else if let data = try? JSONEncoder().encode(list.sorted { $0.ms < $1.ms }) { d.set(data, forKey: "bm:\(videoId)") }
    }

    // MARK: user lists

    @discardableResult
    func createList(_ name: String) -> UserList? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return nil }
        let l = UserList(id: UUID().uuidString, name: n, items: [])
        lists.append(l)
        return l
    }

    func renameList(_ id: String, _ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, let i = lists.firstIndex(where: { $0.id == id }) else { return }
        lists[i].name = n
    }

    func deleteList(_ id: String) { lists.removeAll { $0.id == id } }

    func list(_ id: String, contains metaId: String) -> Bool { lists.first { $0.id == id }?.items.contains { $0.id == metaId } ?? false }

    func toggle(_ m: MetaPreview, inList id: String) {
        guard let i = lists.firstIndex(where: { $0.id == id }) else { return }
        if lists[i].items.contains(where: { $0.id == m.id }) { lists[i].items.removeAll { $0.id == m.id } } else { lists[i].items.insert(m, at: 0) }
    }

    // MARK: backup

    /// The keys a backup carries (settings, library, lists, positions). Keys and sign-ins stay out.
    static let backupKeys = ["addons", "addonsOff", "features", "world", "layout", "subLang", "audioLang", "subSize",
                             "library", "progress", "watched", "recentSearches", "userLists", "customAccent", "kidsLimit",
                             "watchLog", "ratings", "tiers", "tierItems", "monthGoal", "eveningHour", "notes",
                             "collections", "nav.movies", "nav.series", "nav.lists", "nav.hideOnScroll", "nav.badges", "live.nav",
                             "live.playlists", "live.favorites", "live.epg", "settings.playback", "settings.home", "settings.posters",
                             "settings.splash", "settings.font", "servers.media", "followedPeople", "plugins.repos", "settings.titleHidden", "sounds.volume", "settings.glowLevel"] + StreamRules.backupKeys + AppSettings.backupKeys

    /// Re-reads everything after a backup is restored.
    func reloadFromDefaults() {
        addonUrls = (d.stringArray(forKey: "addons")).flatMap { $0.isEmpty ? nil : $0 } ?? Store.defaultAddons
        world = MawjWorld(rawValue: d.string(forKey: "world") ?? "") ?? .sea
        layout = LayoutMode(rawValue: d.string(forKey: "layout") ?? "") ?? .auto
        preferredSubtitle = d.string(forKey: "subLang") ?? "ar"
        preferredAudio = d.string(forKey: "audioLang") ?? ""
        subtitleSize = d.object(forKey: "subSize") as? Double ?? 1.0
        features = (d.dictionary(forKey: "features") as? [String: Bool]) ?? [:]
        watched = Set(d.stringArray(forKey: "watched") ?? [])
        progress = d.data(forKey: "progress").flatMap { try? JSONDecoder().decode([Progress].self, from: $0) } ?? []
        library = d.data(forKey: "library").flatMap { try? JSONDecoder().decode([MetaPreview].self, from: $0) } ?? []
        disabledAddons = Set(d.stringArray(forKey: "addonsOff") ?? [])
        lists = d.data(forKey: "userLists").flatMap { try? JSONDecoder().decode([UserList].self, from: $0) } ?? []
        customAccent = d.integer(forKey: "customAccent")
        kidsLimit = (d.object(forKey: "kidsLimit") as? Int) ?? 90
        collections = d.data(forKey: "collections").flatMap { try? JSONDecoder().decode([MawjCollection].self, from: $0) } ?? []
        loadIdeas()
        catalogVersion += 1
    }

    // MARK: library

    func inLibrary(_ id: String) -> Bool { library.contains { $0.id == id } }

    /// Told about each add (true) or removal (false), so the account copy follows.
    @ObservationIgnored var onLibraryChange: ((MetaPreview, Bool) -> Void)?

    func toggleLibrary(_ m: MetaPreview) {
        let adding = !inLibrary(m.id)
        if adding { library.insert(m, at: 0); lastLocalAdds.insert(m.id); MawjSounds.play(.success) } else { library.removeAll { $0.id == m.id }; lastLocalAdds.remove(m.id) }
        persistLibrary()
        onLibraryChange?(m, adding)
    }

    /// The account's list replaces the local one (titles added here but not yet sent are kept).
    func replaceLibrary(_ items: [MetaPreview]) {
        guard !items.isEmpty else { return }
        let ids = Set(items.map(\.id))
        library = items + library.filter { !ids.contains($0.id) && lastLocalAdds.contains($0.id) }
        persistLibrary()
    }

    @ObservationIgnored private var lastLocalAdds: Set<String> = []

    private func persistLibrary() {
        if let data = try? JSONEncoder().encode(library) { d.set(data, forKey: "library") }
    }

    // MARK: addons switched off (kept installed)

    var disabledAddons: Set<String> = [] { didSet { d.set(Array(disabledAddons), forKey: "addonsOff") } }

    /// The addons in use: installed and not switched off.
    var activeAddonUrls: [String] { addonUrls.filter { !disabledAddons.contains($0) } }

    func setAddon(_ url: String, enabled: Bool) {
        if enabled { disabledAddons.remove(url) } else { disabledAddons.insert(url) }
        catalogVersion += 1
    }

    // MARK: switches

    func feature(_ f: Feature) -> Bool { features[f.rawValue] ?? f.defaultOn }

    func setFeature(_ f: Feature, _ on: Bool) {
        features[f.rawValue] = on
        if !on && f == .privateMode { privateMode = false }
        if !on && f == .kidsProfile { kidsMode = false }
        d.set(features, forKey: "features")
    }

    func binding(_ f: Feature) -> Binding<Bool> {
        Binding(get: { self.feature(f) }, set: { self.setFeature(f, $0) })
    }

    // MARK: addons

    @discardableResult
    func addAddon(_ raw: String) -> Bool {
        guard let clean = Store.normalizeManifestUrl(raw), !addonUrls.contains(clean) else { return false }
        addonUrls.append(clean)
        catalogVersion += 1
        return true
    }

    func replaceAddons(_ urls: [String]) {
        guard urls != addonUrls else { return }
        addonUrls = urls
        catalogVersion += 1
    }

    func removeAddon(_ url: String) {
        addonUrls.removeAll { $0 == url }
        catalogVersion += 1
    }

    func moveAddons(from: IndexSet, to: Int) {
        addonUrls.move(fromOffsets: from, toOffset: to)
        catalogVersion += 1
    }

    /// stremio:// links and a missing /manifest.json are accepted too.
    static func normalizeManifestUrl(_ raw: String) -> String? {
        var u = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if u.isEmpty { return nil }
        if u.hasPrefix("stremio://") { u = "https://" + u.dropFirst("stremio://".count) }
        if !u.hasPrefix("http") { u = "https://" + u }
        if !u.hasSuffix("/manifest.json") {
            while u.hasSuffix("/") { u.removeLast() }
            u += "/manifest.json"
        }
        return u
    }

    // MARK: remembered source

    func rememberSource(_ metaId: String, _ stream: Stream) {
        guard feature(.rememberSource), let data = try? JSONEncoder().encode(stream) else { return }
        d.set(data, forKey: "src:\(metaId)")
    }

    func rememberedSource(_ metaId: String) -> Stream? {
        guard feature(.rememberSource), let data = d.data(forKey: "src:\(metaId)") else { return nil }
        return try? JSONDecoder().decode(Stream.self, from: data)
    }

    // MARK: subtitle delay per title

    func subDelay(_ metaId: String) -> Double { d.double(forKey: "sd:\(metaId)") }
    func saveSubDelay(_ metaId: String, _ seconds: Double) { d.set(seconds, forKey: "sd:\(metaId)") }

    // MARK: progress

    func saveProgress(_ p: Progress) {
        if privateMode { return }
        progress.removeAll { $0.meta.id == p.meta.id }
        let done = p.durationMs > 0 && Double(p.positionMs) > Double(p.durationMs) * 0.92
        if done && !watched.contains(p.videoId) {
            history.append(WatchLog(meta: p.meta, videoId: p.videoId, season: p.season, episode: p.episode, minutes: Int(p.durationMs / 60_000)))
            if history.count > 3000 { history.removeFirst(history.count - 3000) }
        }
        if done { markWatched(p.videoId) }
        if !done && p.positionMs > 30_000 { progress.insert(p, at: 0) }
        if progress.count > 40 { progress.removeLast(progress.count - 40) }
        persistProgress()
    }

    func removeProgress(_ metaId: String) {
        progress.removeAll { $0.meta.id == metaId }
        persistProgress()
    }

    private func persistProgress() {
        if let data = try? JSONEncoder().encode(progress) { d.set(data, forKey: "progress") }
    }

    func position(for videoId: String) -> Int64 { progress.first { $0.videoId == videoId }?.positionMs ?? 0 }
    func progress(for metaId: String) -> Progress? { progress.first { $0.meta.id == metaId } }
    func isWatched(_ videoId: String) -> Bool { watched.contains(videoId) }

    func markWatched(_ videoId: String) {
        guard watched.insert(videoId).inserted else { return }
        d.set(Array(watched.suffix(4000)), forKey: "watched")
    }

    func toggleWatched(_ videoId: String) {
        if watched.contains(videoId) { watched.remove(videoId) } else { watched.insert(videoId) }
        d.set(Array(watched), forKey: "watched")
    }
}

/// A list made by hand («القوائم الخاصة»).
struct UserList: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var items: [MetaPreview]
}
