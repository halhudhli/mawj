package com.nuvio.app.features.settings

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.unit.dp
import com.nuvio.app.features.luxo.LuxoFeatures
import com.nuvio.app.features.luxo.LuxoFeaturesRepository
import com.nuvio.app.features.luxo.lx
import com.nuvio.app.features.luxo.rememberLuxoFeatures

private class LuxoFeatureSwitch(
    val title: String,
    val description: String,
    val read: (LuxoFeatures) -> Boolean,
    val write: (LuxoFeatures, Boolean) -> LuxoFeatures,
)

/** One switch per Luxo extra, so each can be turned off on its own. */
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
internal fun LuxoFeatureSwitches(isTablet: Boolean) {
    val features = rememberLuxoFeatures()
    val tvSwitches = if (!com.nuvio.app.features.luxo.luxoIsTv()) emptyList() else listOf(
        LuxoFeatureSwitch(
            lx("وضع الشاشة الخفيف 📺", "TV light mode 📺"),
            lx("للشاشات الضعيفة: صور بحجم الشاشة، دون إعلان يعمل تلقائياً في الرئيسية، والموج والأيقونات ثابتة دون حركة. يعمل بالكامل بعد إعادة فتح التطبيق", "For slower TVs: screen-sized pictures, no autoplay trailer on Home, the sea and icons stay still. Fully applies after reopening the app"),
            { it.tvLite }, { f, v -> f.copy(tvLite = v) },
        ),
        LuxoFeatureSwitch(
            lx("التنقل بالريموت 🎮", "Remote navigation 🎮"),
            lx("إطار واضح حول العنصر المحدد، والقوائم تمشي بنعومة مع الأسهم", "A clear frame around the selected item, and lists glide with the arrows"),
            { it.tvRemote }, { f, v -> f.copy(tvRemote = v) },
        ),
        LuxoFeatureSwitch(
            lx("أزرار الريموت في المشغل 🔴🟢🟡🔵", "Remote keys in the player"),
            lx("الأحمر للترجمة، والأخضر للصوت، والأصفر لتوقيت الترجمة، والأزرق للسرعة، والضغط المطوّل على «موافق» يفتح لوحة سريعة", "Red subtitles, green audio, yellow subtitle timing, blue speed; hold OK for a quick panel"),
            { it.tvPlayerKeys }, { f, v -> f.copy(tvPlayerKeys = v) },
        ),
        LuxoFeatureSwitch(
            lx("تجهيز البوسترات مسبقاً 🖼️", "Posters fetched ahead 🖼️"),
            lx("تُنزَّل بوسترات الصفوف التالية في الرئيسية قبل الوصول إليها، فتظهر جاهزة عند النزول بالريموت", "Posters of the next home rows are downloaded before reaching them"),
            { it.tvPrefetch }, { f, v -> f.copy(tvPrefetch = v) },
        ),
        LuxoFeatureSwitch(
            lx("صفحة العمل على مراحل ⚡", "Title page in stages ⚡"),
            lx("تظهر الصورة وزر التشغيل فوراً، ثم يُحمَّل الممثلون والأعمال المشابهة وبقية الأقسام بعد لحظة", "Artwork and play show at once; cast, related and the rest follow a moment later"),
            { it.tvStagedDetails }, { f, v -> f.copy(tvStagedDetails = v) },
        ),
        LuxoFeatureSwitch(
            lx("بدء التشغيل الأسرع ▶️", "Faster playback start ▶️"),
            lx("ضبط التحميل المسبق في المشغل ليبدأ العرض أسرع ويتحمّل تذبذب الشبكة القصير", "Player buffering tuned to start sooner and ride out short network dips"),
            { it.tvFastStart }, { f, v -> f.copy(tvFastStart = v) },
        ),
        LuxoFeatureSwitch(
            lx("خلفية البحر على الشاشة 🌊", "Sea background on TV 🌊"),
            lx("تُرسم خلفية البحر خلف الصفحات على الشاشة. عند إيقافها تصبح الصفحات بلون ثابت، وهي أخف على الأجهزة الضعيفة", "The sea behind TV pages; off gives plain pages, lighter on weak boxes"),
            { it.tvSea }, { f, v -> f.copy(tvSea = v) },
        ),
        LuxoFeatureSwitch(
            lx("عدّاد الأداء 📊", "Performance meter 📊"),
            lx("رقم صغير في الزاوية يعرض عدد الإطارات في الثانية والذاكرة المستخدمة، لمعرفة مواضع البطء", "A small corner readout of frames per second and memory in use"),
            { it.perfMeter }, { f, v -> f.copy(perfMeter = v) },
        ),
    )
    val switches = tvSwitches + listOf(
        LuxoFeatureSwitch(
            lx("السلاسل 🎞️", "Franchises 🎞️"),
            lx("فهرس الأعمال ذات الأجزاء المتعددة: أفلام ومسلسلات وأنمي، بترتيب المشاهدة مع علامة على ما تمت مشاهدته", "Multi-part works: movies, series and anime, in watch order with what's been watched"),
            { it.franchises }, { f, v -> f.copy(franchises = v) },
        ),
        LuxoFeatureSwitch(
            lx("القنوات وشركات الإنتاج بتصميم موج 🏢", "Mawj channels and companies 🏢"),
            lx("بطاقات داكنة بشعارات واضحة، وصفحة جديدة لكل شركة فيها الأفلام والمسلسلات مع ترتيب وفلتر تقييم", "Dark cards with clear logos and a new page per company with sorting and a rating filter"),
            { it.companiesRedesign }, { f, v -> f.copy(companiesRedesign = v) },
        ),
        LuxoFeatureSwitch(
            lx("ترجمة الترجمة للعربي 🌐", "Translate subtitles to Arabic 🌐"),
            lx("زر في قائمة المشغل يترجم ترجمة إنجليزية (أو غيرها) للعربي بـ Gemini بنفس التوقيت، وتنحفظ للمرة الجاية", "A player menu item that translates an English (or other) subtitle to Arabic with Gemini, same timing"),
            { it.subtitleTranslate }, { f, v -> f.copy(subtitleTranslate = v) },
        ),
        LuxoFeatureSwitch(
            lx("علامات داخل الحلقة 🔖", "Bookmarks in episodes 🔖"),
            lx("حفظ لحظة مع ملاحظة من قائمة المشغل، والرجوع لها بضغطة، وتظهر في صفحة العمل", "Save a moment with a note from the player menu and jump back to it"),
            { it.bookmarks }, { f, v -> f.copy(bookmarks = v) },
        ),
        LuxoFeatureSwitch(
            lx("توضيح الحوار + صوت ليلي 🗣️🌙", "Dialogue boost + night audio 🗣️🌙"),
            lx("في قائمة المشغل: رفع صوت الكلام، وتهدئة الأصوات العالية ورفع الهادئة", "In the player menu: clearer speech, and loud parts tamed while quiet ones come up"),
            { it.audioFx }, { f, v -> f.copy(audioFx = v) },
        ),
        LuxoFeatureSwitch(
            lx("شارك المشهد مع الترجمة 🎬", "Share the scene with its subtitle 🎬"),
            lx("بطاقة فيها لقطة المشهد وسطر الترجمة واسم العمل، جاهزة للمشاركة", "A card with the frame, the subtitle line and the title, ready to share"),
            { it.shareScene }, { f, v -> f.copy(shareScene = v) },
        ),
        LuxoFeatureSwitch(
            lx("نبهني لما ينزل ⏰", "Release reminders ⏰"),
            lx("للأفلام التي لم تُطرح رقمياً بعد، ولأعمال الممثلين المتابَعين: يصل إشعار عند النزول", "For movies not out digitally yet, and new work from followed actors: a notification when it's out"),
            { it.releaseReminders }, { f, v -> f.copy(releaseReminders = v) },
        ),
        LuxoFeatureSwitch(
            lx("البحث بالوصف والصوت 🔎🎙️", "Search by description and voice 🔎🎙️"),
            lx("يُكتب أو يُقال وصف العمل (مثل «رجل عالق في المريخ») فيظهر العمل", "Type or say what it's about and the title comes up"),
            { it.describeSearch }, { f, v -> f.copy(describeSearch = v) },
        ),
        LuxoFeatureSwitch(
            lx("قارن بين عملين ⚖️", "Compare two titles ⚖️"),
            lx("جنباً إلى جنب: التقييم والمدة والمواسم والإخراج والبطولة ورأي رفيق موج", "Side by side: ratings, runtime, seasons, shared cast and Mawj Companion's take"),
            { it.compareTitles }, { f, v -> f.copy(compareTitles = v) },
        ),
        LuxoFeatureSwitch(
            lx("أغاني البداية والنهاية للأنمي 🎌", "Anime openings & endings 🎌"),
            lx("في الموسيقى: الأوبننق والإندنق الرسمية بالصوت والفيديو من AnimeThemes", "In Music: official openings and endings with audio and video"),
            { it.animeThemes }, { f, v -> f.copy(animeThemes = v) },
        ),
        LuxoFeatureSwitch(
            lx("لوحة الذوق (Bento) 🍱", "Taste board 🍱"),
            lx("في «ذوقي»: اللقب، خريطة العالم، ساعة المشاهدة، العقود، الممثلون والمخرجون والاستوديوهات، توأم الذوق ومزاج كل شهر، مع المشاركة", "In «My taste»: nickname, world map, watch clock, decades, favourite people, taste twin, monthly mood, share"),
            { it.tasteBento }, { f, v -> f.copy(tasteBento = v) },
        ),
        LuxoFeatureSwitch(
            lx("الوقت المتبقي وخطة الإنهاء ⏳", "Time left & plan ⏳"),
            lx("في صفحة المسلسل: كم حلقة وساعة متبقية، ومتى يُنتهى منه حسب عدد الحلقات يومياً", "On a series page: episodes and hours left, and when it'll be finished at your pace"),
            { it.timeLeft }, { f, v -> f.copy(timeLeft = v) },
        ),
        LuxoFeatureSwitch(
            lx("ذاكرة إعدادات كل مسلسل 🧠", "Per-series memory 🧠"),
            lx("لغة الصوت والترجمة وسرعة التشغيل تُحفظ لكل مسلسل وتُطبَّق تلقائياً في حلقاته", "Audio, subtitle and speed are remembered per series and applied to its episodes"),
            { it.seriesMemory }, { f, v -> f.copy(seriesMemory = v) },
        ),
        LuxoFeatureSwitch(
            lx("الوضع الخاص 🕶️", "Private mode 🕶️"),
            lx("زر في «حسابي»: عند تشغيله لا يُسجَّل التقدم ولا السجل ولا يُرسل شيء إلى Trakt", "A button in the profile: while on, no progress, history or Trakt is recorded"),
            { it.privateMode }, { f, v -> f.copy(privateMode = v) },
        ),
        LuxoFeatureSwitch(
            lx("تقدّمك في أعمال الممثل 📊", "تقدّمك في أعمال الممثل 📊"),
            lx("في صفحة الممثل: دائرة بعدد ما شوهد من أعماله، وبالضغط تظهر قائمتا ما شوهد وما لم يُشاهَد", "في صفحة الممثل: دائرة بعدد ما شوهد من أعماله، وبالضغط تظهر قائمتا ما شوهد وما لم يُشاهَد"),
            { it.actorProgress }, { f, v -> f.copy(actorProgress = v) },
        ),
        LuxoFeatureSwitch(
            lx("من أين أبدأ؟ 🧭", "من أين أبدأ؟ 🧭"),
            lx("ثلاثة اختيارات من أعمال الممثل غير المشاهَدة: الأعلى تقييماً، والأشهر، وجوهرة مخفية", "ثلاثة اختيارات من أعمال الممثل غير المشاهَدة: الأعلى تقييماً، والأشهر، وجوهرة مخفية"),
            { it.actorStartHere }, { f, v -> f.copy(actorStartHere = v) },
        ),
        LuxoFeatureSwitch(
            lx("ماراثون الممثل 🍿", "ماراثون الممثل 🍿"),
            lx("أفضل أعماله غير المشاهَدة مرتبة زمنياً، مع إضافتها كلها إلى المكتبة بضغطة", "أفضل أعماله غير المشاهَدة مرتبة زمنياً، مع إضافتها كلها إلى المكتبة بضغطة"),
            { it.actorMarathon }, { f, v -> f.copy(actorMarathon = v) },
        ),
        LuxoFeatureSwitch(
            lx("صوره عبر السنين 📸", "صوره عبر السنين 📸"),
            lx("صور الممثل من أعماله مرتبة بالسنة من بداياته إلى اليوم", "صور الممثل من أعماله مرتبة بالسنة من بداياته إلى اليوم"),
            { it.actorPhotosYears }, { f, v -> f.copy(actorPhotosYears = v) },
        ),
        LuxoFeatureSwitch(
            lx("الأدوار الصوتية 🎙️", "الأدوار الصوتية 🎙️"),
            lx("قسم للأعمال التي أدّى فيها الممثل بصوته", "قسم للأعمال التي أدّى فيها الممثل بصوته"),
            { it.actorVoiceRoles }, { f, v -> f.copy(actorVoiceRoles = v) },
        ),
        LuxoFeatureSwitch(
            lx("قارن ممثلين ⚖️", "قارن ممثلين ⚖️"),
            lx("مقارنة الممثل بآخر: عدد الأعمال والتقييم وسنوات المسيرة والأعمال التي جمعتهما", "مقارنة الممثل بآخر: عدد الأعمال والتقييم وسنوات المسيرة والأعمال التي جمعتهما"),
            { it.actorCompare }, { f, v -> f.copy(actorCompare = v) },
        ),
        LuxoFeatureSwitch(
            lx("لعبة الدرجات الست 🔗", "لعبة الدرجات الست 🔗"),
            lx("أقصر طريق بين ممثلَين عبر الأعمال المشتركة", "أقصر طريق بين ممثلَين عبر الأعمال المشتركة"),
            { it.actorSixDegrees }, { f, v -> f.copy(actorSixDegrees = v) },
        ),
        LuxoFeatureSwitch(
            lx("من أي عمل هذه اللقطة؟ 🎯", "من أي عمل هذه اللقطة؟ 🎯"),
            lx("لعبة: تظهر لقطة من أعمال الممثل ويُخمَّن العمل من ثلاثة خيارات", "لعبة: تظهر لقطة من أعمال الممثل ويُخمَّن العمل من ثلاثة خيارات"),
            { it.actorStillQuiz }, { f, v -> f.copy(actorStillQuiz = v) },
        ),
        LuxoFeatureSwitch(
            lx("مسيرته حول العالم 🌍", "مسيرته حول العالم 🌍"),
            lx("الدول التي صُنعت فيها أشهر أعمال الممثل", "الدول التي صُنعت فيها أشهر أعمال الممثل"),
            { it.actorWorldMap }, { f, v -> f.copy(actorWorldMap = v) },
        ),
        LuxoFeatureSwitch(
            lx("حقائق سريعة عن الممثل 💡", "حقائق سريعة عن الممثل 💡"),
            lx("معلومات موثوقة عن مسيرته (عبر Gemini)", "معلومات موثوقة عن مسيرته (عبر Gemini)"),
            { it.actorFacts }, { f, v -> f.copy(actorFacts = v) },
        ),
        LuxoFeatureSwitch(
            lx("تذكير بعيد ميلاد الممثل 🎂", "تذكير بعيد ميلاد الممثل 🎂"),
            lx("تنبيه في يوم ميلاده مع اقتراح عمل من أعماله", "تنبيه في يوم ميلاده مع اقتراح عمل من أعماله"),
            { it.actorBirthday }, { f, v -> f.copy(actorBirthday = v) },
        ),
        LuxoFeatureSwitch(
            lx("تفاصيل الممثل في «ذوقي» 🎭", "تفاصيل الممثل في «ذوقي» 🎭"),
            lx("بالضغط على ممثل في «الممثلون الأكثر حضوراً» تظهر الأعمال التي شوهدت له", "بالضغط على ممثل في «الممثلون الأكثر حضوراً» تظهر الأعمال التي شوهدت له"),
            { it.tasteActorDetail }, { f, v -> f.copy(tasteActorDetail = v) },
        ),
        LuxoFeatureSwitch(
            lx("قاعة العرض لصفحة الشركة 🎭", "قاعة العرض لصفحة الشركة 🎭"),
            lx("صفحة شركة الإنتاج كقاعة سينما: شاشة وستائر وشريط فيلم للعصور والأعمال الأيقونية والجوائز", "صفحة شركة الإنتاج كقاعة سينما: شاشة وستائر وشريط فيلم للعصور والأعمال الأيقونية والجوائز"),
            { it.companyHall }, { f, v -> f.copy(companyHall = v) },
        ),
        LuxoFeatureSwitch(
            lx("عرض مختصر لبيانات المصدر 🧾", "Compact stream details 🧾"),
            lx("تختصر بطاقة المصدر نص الإضافة في أربعة أسطر: الدقة، والصورة، والصوت، والحجم. عند الإيقاف يظهر نص الإضافة كاملاً", "Stream cards show four short lines instead of the add-on's full text"),
            { it.compactStreamInfo }, { f, v -> f.copy(compactStreamInfo = v) },
        ),
        LuxoFeatureSwitch(
            lx("حركة البوسترات ✨", "Poster motion ✨"),
            lx("البوسترات الظاهرة على الشاشة تقترب وتبتعد بهدوء وتعبرها لمعة خفيفة، وتتوقف الحركة أثناء التمرير", "Visible posters drift gently with a passing sheen; motion pauses while scrolling"),
            { it.posterMotion }, { f, v -> f.copy(posterMotion = v) },
        ),
        LuxoFeatureSwitch(
            lx("تحسين الصورة في المشغل 🎬", "Picture enhancements 🎬"),
            lx("في قائمة المشغل: مطابقة سرعة الشاشة مع الفيلم، ونعومة الحركة، وتحسين الدقة (Anime4K)، وإزالة التكتل", "Player menu: refresh-rate matching, smooth motion, upscaling (Anime4K) and deband"),
            { it.picturePack }, { f, v -> f.copy(picturePack = v) },
        ),
        LuxoFeatureSwitch(
            lx("تحسين الصوت في المشغل 🎧", "Sound enhancements 🎧"),
            lx("في قائمة المشغل: صوت محيطي للسماعات، وتوحيد مستوى الصوت بين المصادر، وتعويض تأخير سماعات البلوتوث لكل سماعة", "Player menu: headphone surround, loudness levelling and per-headset Bluetooth delay"),
            { it.soundPack }, { f, v -> f.copy(soundPack = v) },
        ),
        LuxoFeatureSwitch(
            lx("تبديل البوسترات", "Rotating posters"),
            lx("إذا كان للعمل أكثر من بوستر تتناوب بهدوء، العربية أولاً ثم غيرها", "Titles with several posters show them in turn"),
            { it.posterRotate }, { f, v -> f.copy(posterRotate = v) },
        ),
        LuxoFeatureSwitch(
            lx("حفظ توقيت الترجمة لكل عمل", "Keep subtitle timing per title"),
            lx("عند تعديل توقيت الترجمة في حلقة يُحفظ لباقي حلقات المسلسل وللفيلم، ويعود تلقائياً في المرة القادمة", "A timing fix is kept for the whole series and comes back next time"),
            { it.subtitleDelayPerTitle }, { f, v -> f.copy(subtitleDelayPerTitle = v) },
        ),
        LuxoFeatureSwitch(
            lx("إصلاح ترميز الترجمة 🔤", "Subtitle encoding fix 🔤"),
            lx("تُقرأ كل ملفات الترجمة بقاعدة واحدة: ملف UTF-8 السليم يبقى كما هو، والعربي المحفوظ بترميز ويندوز يُصلَح تلقائياً، مع خيار يدوي في قائمة المشغل", "Every subtitle is read by one rule: valid UTF-8 stays as it is, Arabic in the Windows encoding is repaired, with a manual choice in the player menu"),
            { it.subtitleEncodingFix }, { f, v -> f.copy(subtitleEncodingFix = v) },
        ),
        LuxoFeatureSwitch(
            lx("فتح العمل بلا انتظار 🖼️", "Instant title opening 🖼️"),
            lx("عند فتح عمل من الرئيسية تظهر صورته وشعاره وقصته فوراً بدل شاشة سوداء، إلى أن تكتمل صفحته", "A title opened from a row shows its artwork, logo and story at once instead of a black screen while its page loads"),
            { it.openingPreview }, { f, v -> f.copy(openingPreview = v) },
        ),
        LuxoFeatureSwitch(
            lx("التقييم بأطوار القمر", "Moon ratings"),
            lx("هلال للتقييم المنخفض يكبر حتى يصير بدراً عند 9 فأعلى، بدل النجمة", "A crescent that grows to a full moon"),
            { it.moonRatings }, { f, v -> f.copy(moonRatings = v) },
        ),
        LuxoFeatureSwitch(
            lx("التحميل بأطوار القمر", "Moon loader"),
            lx("علامة التحميل قمر يمر من هلال إلى بدر بدل الدائرة الدوّارة", "The loader is the moon waxing and waning"),
            { it.moonLoader }, { f, v -> f.copy(moonLoader = v) },
        ),
        LuxoFeatureSwitch(
            lx("خط الأفق", "Horizon line"),
            lx("خط ذهبي رفيع تقف عليه عناوين الأقسام", "A thin gold line under section titles"),
            { it.horizonLine }, { f, v -> f.copy(horizonLine = v) },
        ),
        LuxoFeatureSwitch(
            lx("ختم موج", "Mawj seal"),
            lx("ختم ذهبي صغير على بوستر العمل المكتمل", "A gold seal on finished titles"),
            { it.finishedStamp }, { f, v -> f.copy(finishedStamp = v) },
        ),
        LuxoFeatureSwitch(
            lx("الجزر خريطة بحرية", "Islands as a sea chart"),
            lx("بطاقات «الجزر» على شكل جزر، مع طرق بحرية ووردة بوصلة", "Island-shaped cards with routes and a compass rose"),
            { it.islandsChart }, { f, v -> f.copy(islandsChart = v) },
        ),
        LuxoFeatureSwitch(
            lx("بطاقات التذاكر", "Ticket cards"),
            lx("الأعمال القادمة على شكل تذكرة سينما بخط قطع وتاريخ", "Coming titles as cinema tickets"),
            { it.ticketCards }, { f, v -> f.copy(ticketCards = v) },
        ),
        LuxoFeatureSwitch(
            lx("ملمس الفيلم", "Film grain"),
            lx("حبيبات ثابتة خفيفة جداً فوق الخلفية", "Very light still grain over the background"),
            { it.filmGrain }, { f, v -> f.copy(filmGrain = v) },
        ),
        LuxoFeatureSwitch(
            lx("دفتر الرحلة", "Logbook journal"),
            lx("«مذكراتي» بشكل دفتر ربان: أسطر مخططة والتاريخ في الهامش", "The journal as a captain's logbook"),
            { it.journalLog }, { f, v -> f.copy(journalLog = v) },
        ),
        LuxoFeatureSwitch(
            lx("رسومات الصفحات الفارغة", "Empty page drawings"),
            lx("قارب للقوائم الفارغة، ومنارة لانقطاع الاتصال، وشبكة فارغة للبحث بلا نتائج", "A boat, a lighthouse and an empty net"),
            { it.sceneArt }, { f, v -> f.copy(sceneArt = v) },
        ),
        LuxoFeatureSwitch(
            lx("اسم العمل بخط الشعار", "Title in the logo font"),
            lx("الاسم العربي في صفحة العمل بخط ثمانية سيرف ديسبلاي سواش", "Arabic titles in the logo's swash font"),
            { it.swashTitles }, { f, v -> f.copy(swashTitles = v) },
        ),
        LuxoFeatureSwitch(
            lx("عوالم موج", "Mawj worlds"),
            lx("كل ثيم من ثيمات موج يرسم خلفيته الحية: الفجر، والكثبان، والشفق، والمرجان، والمجرة، والسدو", "Each Mawj theme draws its own living background"),
            { it.mawjWorlds }, { f, v -> f.copy(mawjWorlds = v) },
        ),
        LuxoFeatureSwitch(
            lx("الثيم حسب الوقت", "Theme by time"),
            lx("«الفجر» من السادسة صباحاً إلى السادسة مساءً، والثيم المختار في الليل", "Dawn by day, the chosen theme by night"),
            { it.themeByTime }, { f, v -> f.copy(themeByTime = v) },
        ),
        LuxoFeatureSwitch(
            lx("تصميم مشغّل موج", "Mawj player look"),
            lx("الاسم أعلى الشاشة، وحلقة ذهبية حول زر التشغيل، ورصيف زجاجي واحد بالأدوات بأسمائها، و«المزيد» بكل الأدوات في مجموعات", "The name at the top, a gold ring, one glass dock and a grouped «More» sheet"),
            { it.mawjPlayerLook }, { f, v -> f.copy(mawjPlayerLook = v) },
        ),
        LuxoFeatureSwitch(
            lx("خلفية فيديو", "Video background"),
            lx("بحر حقيقي مصوَّر خلف الصفحات في «بحر موج»، ويتوقف في وضع الخفة وأثناء التشغيل", "A filmed sea behind the pages in «Mawj sea»"),
            { it.worldVideo }, { f, v -> f.copy(worldVideo = v) },
        ),
        LuxoFeatureSwitch(
            lx("فك ترميز آمن", "Safe hardware decoding"),
            lx("يمنع إغلاق التطبيق في منتصف المشاهدة على بعض أجهزة كوالكوم؛ يُطبَّق عند تشغيل الفيديو التالي", "Stops mid-film closing on some Qualcomm devices; applies from the next video"),
            { it.safeHwdec }, { f, v -> f.copy(safeHwdec = v) },
        ),
        LuxoFeatureSwitch(
            lx("أيقونات متحركة", "Animated icons"),
            lx("أيقونات الشريط والإعدادات تتحرك مرة واحدة عند اختيارها أو ظهورها ثم تهدأ", "Rail and settings icons move once, then rest"),
            { it.mawjAnimatedIcons }, { f, v -> f.copy(mawjAnimatedIcons = v) },
        ),
        LuxoFeatureSwitch(
            lx("أصوات التنقل", "Navigation sounds"),
            lx("موجة قصيرة عند فتح الصفحات، وانسحاب الماء عند الرجوع، ولمعة عند الإضافة", "Short sea cues while moving around"),
            { it.mawjUiSounds }, { f, v -> f.copy(mawjUiSounds = v) },
        ),
        LuxoFeatureSwitch(
            lx("بحر هادئ في الخلفية", "Calm sea in the background"),
            lx("صوت بحر خافت في الصفحة الرئيسية، يتوقف عند التشغيل", "A faint sea on the home page"),
            { it.mawjAmbientSea }, { f, v -> f.copy(mawjAmbientSea = v) },
        ),
        LuxoFeatureSwitch(
            lx("واجهة موج الجديدة 🌊", "New Mawj look 🌊"),
            lx("مسرح سينمائي أعلى الصفحات، وموجة ذهبية متحركة، وألوان «بحر موج». تُختار ألوان أخرى من قائمة الثيمات", "Cinematic stage on top of pages and the gold wave"),
            { it.mawjStage }, { f, v -> f.copy(mawjStage = v) },
        ),
        LuxoFeatureSwitch(
            lx("غلاف الملف الشخصي 🖼️", "Profile cover 🖼️"),
            lx("أعلى صفحة الملف الشخصي: غلاف عريض من الأعمال المشاهدة، والصورة والاسم، وأرقام المشاهدة، وصفوف «قوائمي»", "Top of the profile page: a wide cover, photo, numbers and your lists"),
            { it.profileCover }, { f, v -> f.copy(profileCover = v) },
        ),
        LuxoFeatureSwitch(
            lx("أفضل 10 بالأرقام 🔟", "Top 10 numbers 🔟"),
            lx("صفوف الأكثر شعبية والرائج تعرض أول عشرة أعمال برقم كبير خلف كل بوستر", "Popular and trending rows show their first ten with a big rank number"),
            { it.top10Rank }, { f, v -> f.copy(top10Rank = v) },
        ),
        LuxoFeatureSwitch(
            lx("ترجمة من ملف 📄", "Subtitle from file 📄"),
            lx("زر في قائمة المشغل لاختيار ملف ترجمة من الجهاز (srt أو vtt أو ass)، ويُكتشف ترميز الملف تلقائياً", "Player menu button to load a subtitle file from the device; its encoding is detected automatically"),
            { it.subtitleFromFile }, { f, v -> f.copy(subtitleFromFile = v) },
        ),
        LuxoFeatureSwitch(
            lx("الكتالوج المتحرك 🎞️", "الكتالوج المتحرك 🎞️"),
            lx("بطاقات التصنيفات والمنصات والشبكات تتحرك: صور تتقلب ولمعة تعبر الشعار", "بطاقات التصنيفات والمنصات والشبكات تتحرك: صور تتقلب ولمعة تعبر الشعار"),
            { it.animatedCatalog }, { f, v -> f.copy(animatedCatalog = v) },
        ),
        LuxoFeatureSwitch(
            lx("بطاقة عضوية موج 💳", "Mawj membership card 💳"),
            lx("أعلى صفحة الملف: بطاقة عضوية تلمع وتميل مع الجهاز، ودرجتها ترتقي بساعات المشاهدة (برونزية، فضية، ذهبية، ماسية)", "A tilting membership card that levels up with watch time"),
            { it.membershipCard }, { f, v -> f.copy(membershipCard = v) },
        ),
        LuxoFeatureSwitch(
            lx("تحميل متعدد الاتصالات ⚡", "Multi-connection download ⚡"),
            lx("يُقسَّم الملف الكبير إلى أجزاء تُحمَّل معاً (8 اتصالات، و4 على الشاشة)، فيتضاعف التحميل من TorBox وReal-Debrid وأمثالهما. ويُستأنف كل جزء من حيث توقف", "Splits big files into parts downloaded together"),
            { it.fastDownload }, { f, v -> f.copy(fastDownload = v) },
        ),
        LuxoFeatureSwitch(
            lx("«أكمل المشاهدة» في واجهة Google TV 📺", "«أكمل المشاهدة» في واجهة Google TV 📺"),
            lx("ما بدأته يظهر في صف «أكمل المشاهدة» في الشاشة الرئيسية للتلفزيون ويُفتح مباشرة (على الشاشة فقط)", "ما بدأته يظهر في صف «أكمل المشاهدة» في الشاشة الرئيسية للتلفزيون ويُفتح مباشرة (على الشاشة فقط)"),
            { it.googleTvRow }, { f, v -> f.copy(googleTvRow = v) },
        ),
        LuxoFeatureSwitch(
            lx("أقرب حلقة في الويدجت ⏳", "أقرب حلقة في الويدجت ⏳"),
            lx("يُضاف إلى ويدجت «تابع المشاهدة» سطر بأقرب حلقة قادمة من متابعاتك وموعدها", "يُضاف إلى ويدجت «تابع المشاهدة» سطر بأقرب حلقة قادمة من متابعاتك وموعدها"),
            { it.widgetNext }, { f, v -> f.copy(widgetNext = v) },
        ),
        LuxoFeatureSwitch(
            lx("الشاشة الثانية 📱", "الشاشة الثانية 📱"),
            lx("أثناء المشاهدة على التلفزيون: يعرض التابلت ما يُعرض الآن وممثلي الحلقة ومعلومات «هل تعلم؟» بلا حرق", "أثناء المشاهدة على التلفزيون: يعرض التابلت ما يُعرض الآن وممثلي الحلقة ومعلومات «هل تعلم؟» بلا حرق"),
            { it.secondScreen }, { f, v -> f.copy(secondScreen = v) },
        ),
        LuxoFeatureSwitch(
            lx("خلفية من المشهد 🖼️", "خلفية من المشهد 🖼️"),
            lx("من قائمة المشغّل: تُجعل اللقطة الحالية خلفية للجهاز", "من قائمة المشغّل: تُجعل اللقطة الحالية خلفية للجهاز"),
            { it.sceneWallpaper }, { f, v -> f.copy(sceneWallpaper = v) },
        ),
        LuxoFeatureSwitch(
            lx("اقتراح المساء 🌙", "اقتراح المساء 🌙"),
            lx("تنبيه واحد كل مساء باقتراح مبني على الذوق: أعمال تشبه ما شوهد مؤخراً ولم تُشاهَد بعد", "تنبيه واحد كل مساء باقتراح مبني على الذوق: أعمال تشبه ما شوهد مؤخراً ولم تُشاهَد بعد"),
            { it.eveningPick }, { f, v -> f.copy(eveningPick = v) },
        ),
        LuxoFeatureSwitch(
            lx("ذكريات المشاهدة 🎞️", "ذكريات المشاهدة 🎞️"),
            lx("تنبيه لطيف عندما يوافق اليوم تاريخ بدء مشاهدة عمل في سنة سابقة", "تنبيه لطيف عندما يوافق اليوم تاريخ بدء مشاهدة عمل في سنة سابقة"),
            { it.watchMemories }, { f, v -> f.copy(watchMemories = v) },
        ),
        LuxoFeatureSwitch(
            lx("كم عندي وقت؟ ⏳", "كم عندي وقت؟ ⏳"),
            lx("قاعة في «حسابي»: يُختار الوقت المتاح فتظهر أعمال تنتهي خلاله", "قاعة في «حسابي»: يُختار الوقت المتاح فتظهر أعمال تنتهي خلاله"),
            { it.timeBudget }, { f, v -> f.copy(timeBudget = v) },
        ),
        LuxoFeatureSwitch(
            lx("التقييم بعد المشاهدة ⭐", "التقييم بعد المشاهدة ⭐"),
            lx("بعد انتهاء فيلم أو آخر حلقة من مسلسل يُسأل عن رأيك بالإيموجي، ويُرسل إلى Trakt إن كان مربوطاً", "بعد انتهاء فيلم أو آخر حلقة من مسلسل يُسأل عن رأيك بالإيموجي، ويُرسل إلى Trakt إن كان مربوطاً"),
            { it.rateAfter }, { f, v -> f.copy(rateAfter = v) },
        ),
        LuxoFeatureSwitch(
            lx("تقويم الأنمي الموسمي 🌸", "تقويم الأنمي الموسمي 🌸"),
            lx("أنميات الموسم الحالي مرتبة بأيام العرض وأوقاتها بتوقيت جهازك (من AniList)", "أنميات الموسم الحالي مرتبة بأيام العرض وأوقاتها بتوقيت جهازك (من AniList)"),
            { it.animeSeason }, { f, v -> f.copy(animeSeason = v) },
        ),
        LuxoFeatureSwitch(
            lx("ماذا نشاهد معاً؟ 👨‍👩‍👧", "ماذا نشاهد معاً؟ 👨‍👩‍👧"),
            lx("تُختار الملفات الحاضرة فتظهر الأعمال المشتركة في قوائمهم ولم يشاهدها أحد", "تُختار الملفات الحاضرة فتظهر الأعمال المشتركة في قوائمهم ولم يشاهدها أحد"),
            { it.watchTogether }, { f, v -> f.copy(watchTogether = v) },
        ),
        LuxoFeatureSwitch(
            lx("اختبار الحلقة 🧠", "اختبار الحلقة 🧠"),
            lx("من قائمة المشغّل: ثلاثة أسئلة خفيفة عن الحلقة التي انتهت (عبر Gemini)", "من قائمة المشغّل: ثلاثة أسئلة خفيفة عن الحلقة التي انتهت (عبر Gemini)"),
            { it.episodeQuiz }, { f, v -> f.copy(episodeQuiz = v) },
        ),
        LuxoFeatureSwitch(
            lx("ترتيبي الخاص 🏆", "ترتيبي الخاص 🏆"),
            lx("قاعة في «حسابي» لترتيب ما شوهد في مراتب S وA وB وC وD", "قاعة في «حسابي» لترتيب ما شوهد في مراتب S وA وB وC وD"),
            { it.tierList }, { f, v -> f.copy(tierList = v) },
        ),
        LuxoFeatureSwitch(
            lx("الموسيقى التصويرية 🎵", "الموسيقى التصويرية 🎵"),
            lx("أغاني العمل ومتى تُسمع، مع فتحها في أنغامي أو سبوتيفاي أو يوتيوب (عبر Gemini)", "أغاني العمل ومتى تُسمع، مع فتحها في أنغامي أو سبوتيفاي أو يوتيوب (عبر Gemini)"),
            { it.soundtrack }, { f, v -> f.copy(soundtrack = v) },
        ),
        LuxoFeatureSwitch(
            lx("مواقع التصوير 📍", "مواقع التصوير 📍"),
            lx("الأماكن الحقيقية التي صُوّر فيها العمل، وكل موقع يُفتح على الخريطة (عبر Gemini)", "الأماكن الحقيقية التي صُوّر فيها العمل، وكل موقع يُفتح على الخريطة (عبر Gemini)"),
            { it.filmingLocations }, { f, v -> f.copy(filmingLocations = v) },
        ),
        LuxoFeatureSwitch(
            lx("هل تعلم؟ 💡", "هل تعلم؟ 💡"),
            lx("معلومات من خلف الكواليس عن العمل بلا حرق (عبر Gemini)", "معلومات من خلف الكواليس عن العمل بلا حرق (عبر Gemini)"),
            { it.trivia }, { f, v -> f.copy(trivia = v) },
        ),
        LuxoFeatureSwitch(
            lx("بين الرواية والشاشة 📖", "بين الرواية والشاشة 📖"),
            lx("إن كان العمل مقتبساً من كتاب: أهم الفروق بينهما، بعد تنبيه الحرق (عبر Gemini)", "إن كان العمل مقتبساً من كتاب: أهم الفروق بينهما، بعد تنبيه الحرق (عبر Gemini)"),
            { it.bookVsScreen }, { f, v -> f.copy(bookVsScreen = v) },
        ),
        LuxoFeatureSwitch(
            lx("أين يُعرض رسمياً؟ 📺", "أين يُعرض رسمياً؟ 📺"),
            lx("المنصات الرسمية التي يتوفر فيها العمل في السعودية (من TMDB)", "المنصات الرسمية التي يتوفر فيها العمل في السعودية (من TMDB)"),
            { it.whereToWatch }, { f, v -> f.copy(whereToWatch = v) },
        ),
        LuxoFeatureSwitch(
            lx("دليل المحتوى للأهل 👪", "دليل المحتوى للأهل 👪"),
            lx("التصنيف العمري ومستوى العنف والألفاظ والمشاهد غير اللائقة قبل المشاهدة", "التصنيف العمري ومستوى العنف والألفاظ والمشاهد غير اللائقة قبل المشاهدة"),
            { it.parentsGuide }, { f, v -> f.copy(parentsGuide = v) },
        ),
        LuxoFeatureSwitch(
            lx("ملاحظاتي 📝", "ملاحظاتي 📝"),
            lx("ملاحظة خاصة لكل عمل لا يراها غيرك", "ملاحظة خاصة لكل عمل لا يراها غيرك"),
            { it.personalNotes }, { f, v -> f.copy(personalNotes = v) },
        ),
        LuxoFeatureSwitch(
            lx("شاهدته خارج موج 🎟️", "شاهدته خارج موج 🎟️"),
            lx("تسجيل ما شوهد في السينما أو على منصة أخرى ليكتمل السجل و«ذوقي»", "تسجيل ما شوهد في السينما أو على منصة أخرى ليكتمل السجل و«ذوقي»"),
            { it.watchedOutside }, { f, v -> f.copy(watchedOutside = v) },
        ),
        LuxoFeatureSwitch(
            lx("دليل الحلقات الحشو 🏷️", "Filler guide 🏷️"),
            lx("في الأنمي الطويل (كونان، ون بيس، ناروتو…) تظهر شارة «حشو» أو «مختلط» بجانب رقم الحلقة", "Filler/mixed badges next to anime episode numbers"),
            { it.fillerGuide }, { f, v -> f.copy(fillerGuide = v) },
        ),
        LuxoFeatureSwitch(
            lx("تخطّي الحشو تلقائياً ⏭️", "Skip filler ⏭️"),
            lx("عند الانتقال إلى الحلقة التالية تُتخطّى حلقات الحشو وتُشغَّل أول حلقة من القصة الأصلية", "Autoplay jumps over filler episodes"),
            { it.fillerSkip }, { f, v -> f.copy(fillerSkip = v) },
        ),
        LuxoFeatureSwitch(
            lx("شرح النهاية 🎬", "Ending explained 🎬"),
            lx("زر في رفيق موج يشرح نهاية العمل ومعناها، ويُطلب تأكيد قبل عرض الحرق", "A companion button that explains the ending, after a spoiler confirmation"),
            { it.endingExplained }, { f, v -> f.copy(endingExplained = v) },
        ),
        LuxoFeatureSwitch(
            lx("خريطة تقييم الحلقات 🟩", "Episode ratings map 🟩"),
            lx("في صفحة المسلسل: مربع لكل حلقة ملوّن بحسب تقييمها، موسماً بموسم", "On series pages: a square per episode coloured by its rating"),
            { it.episodeMap }, { f, v -> f.copy(episodeMap = v) },
        ),
        LuxoFeatureSwitch(
            lx("ما بدأته ولم يكتمل ⏸️", "Started, not finished ⏸️"),
            lx("قاعة في «حسابي» تجمع الأعمال المتوقفة منذ أكثر من ثلاثة أسابيع، مع الإكمال أو الإخفاء", "A profile hall with titles paused for over three weeks"),
            { it.unfinished }, { f, v -> f.copy(unfinished = v) },
        ),
        LuxoFeatureSwitch(
            lx("من في المشهد؟ 👤", "Who's in this scene? 👤"),
            lx("من قائمة المشغّل: تُلتقط الصورة الحالية ويُتعرَّف على الممثلين الظاهرين فيها وشخصياتهم (عبر Gemini)", "From the player menu: identifies the actors in the current frame (via Gemini)"),
            { it.whoInScene }, { f, v -> f.copy(whoInScene = v) },
        ),
        LuxoFeatureSwitch(
            lx("حد يومي لملف الأطفال ⏱️", "Kids daily limit ⏱️"),
            lx("مدة مشاهدة يومية لملف الأطفال، يتوقف بعدها التشغيل ويُطلب الرمز للزيادة", "A daily watch time for the kids profile; the PIN adds more"),
            { it.kidsTimeLimit }, { f, v -> f.copy(kidsTimeLimit = v) },
        ),
        LuxoFeatureSwitch(
            lx("التحدث مع الرفيق 🎙️", "Talk to the companion 🎙️"),
            lx("سؤال الرفيق بالصوت، وتُقرأ الإجابة بصوت مسموع", "Ask the companion by voice; the answer is read aloud"),
            { it.companionVoice }, { f, v -> f.copy(companionVoice = v) },
        ),
        LuxoFeatureSwitch(
            lx("حجب إعلانات يوتيوب 🚫", "YouTube ad blocking 🚫"),
            lx("في صفحة يوتيوب داخل موج: تُحجب طلبات الإعلانات، ويُتخطّى أي إعلان يظهر في الفيديو تلقائياً، وتُخفى بطاقات الإعلانات من الصفحات", "Blocks and skips ads in Mawj's YouTube page"),
            { it.youtubeAdBlock }, { f, v -> f.copy(youtubeAdBlock = v) },
        ),
        LuxoFeatureSwitch(
            lx("يوتيوب ▶️", "YouTube ▶️"),
            lx("قاعة في «حسابي» تفتح يوتيوب الرسمي داخل التطبيق، على التابلت والشاشة", "A profile hall that opens the official YouTube site in the app; on TV the official YouTube app opens"),
            { it.youtube }, { f, v -> f.copy(youtube = v) },
        ),
        LuxoFeatureSwitch(
            lx("لعبة «خمّن العمل» 🎯", "«Guess the title» 🎯"),
            lx("تظهر لقطة مموّهة من عمل تمت مشاهدته، ويُختار اسمه من أربعة خيارات", "A blurred frame from something watched; pick the right title of four"),
            { it.guessGame }, { f, v -> f.copy(guessGame = v) },
        ),
        LuxoFeatureSwitch(
            lx("شاشة التوقف 🌌", "Screensaver 🌌"),
            lx("بعد مدة بدون استخدام: خلفيات الأعمال تتحرك ببطء مع الساعة (أي لمسة أو زر يُعيد التطبيق)", "After idle time: slow-moving backdrops with the clock (any touch or key returns)"),
            { it.screensaver }, { f, v -> f.copy(screensaver = v) },
        ),
        LuxoFeatureSwitch(
            lx("صفوف «لأنه تمت مشاهدة…» 🧩", "«Because you watched» rows 🧩"),
            lx("في الرئيسية: اقتراحات مبنية على آخر الأعمال التي تمت مشاهدتها", "On the home: picks based on what was watched last"),
            { it.becauseWatched }, { f, v -> f.copy(becauseWatched = v) },
        ),
        LuxoFeatureSwitch(
            lx("دليل الشخصيات بدون حرق 👥", "Spoiler-free character guide 👥"),
            lx("في صفحة العمل: الشخصيات الرئيسية ومن يؤديها، حتى الحلقة التي تمت مشاهدتها فقط", "On the details page: main characters and who plays them, only up to where you are"),
            { it.characterGuide }, { f, v -> f.copy(characterGuide = v) },
        ),
        LuxoFeatureSwitch(
            lx("سابقًا في… 📺", "Previously on… 📺"),
            lx("عند العودة إلى مسلسل بعد انقطاع، يُعرض قبل الحلقة ملخص قصير للحلقة السابقة دون كشف للأحداث", "After a break, a short spoiler-free recap of the previous episode"),
            { it.previouslyOn }, { f, v -> f.copy(previouslyOn = v) },
        ),
        LuxoFeatureSwitch(
            lx("أين قيلت هذه العبارة؟ 🔎", "Where was this said? 🔎"),
            lx("تُكتب عبارة من عمل، فيُحدَّد الموسم والحلقة والدقيقة التي قيلت فيها تقريبًا", "Type a line and find the season, episode and minute"),
            { it.quoteFinder }, { f, v -> f.copy(quoteFinder = v) },
        ),
        LuxoFeatureSwitch(
            lx("العبارات المحفوظة 💬", "Saved quotes 💬"),
            lx("من قائمة المشغّل تُحفظ عبارة الترجمة الظاهرة، وتُجمع في صفحة العمل وتُشارك كبطاقة", "Save the subtitle line on screen; collected on the title page and shareable"),
            { it.quotes }, { f, v -> f.copy(quotes = v) },
        ),
        LuxoFeatureSwitch(
            lx("مقطع متحرك 🎞️", "Animated clip 🎞️"),
            lx("من قائمة المشغّل يُسجَّل مقطع متحرك (GIF) مدته أربع ثوانٍ ويُحفظ في الصور", "Record a 4-second GIF from the player into Photos"),
            { it.gifClip }, { f, v -> f.copy(gifClip = v) },
        ),
        LuxoFeatureSwitch(
            lx("المصدر الذكي 🎯", "Smart source 🎯"),
            lx("تُحدَّد الجودة والحجم والكلمات المفضلة مرة واحدة، فيُختار أفضل مصدر ويبدأ التشغيل مباشرة", "Set quality, size and preferred words once; the best source plays directly"),
            { it.smartSource }, { f, v -> f.copy(smartSource = v) },
        ),
        LuxoFeatureSwitch(
            lx("التحكم بالشاشة 📱", "Remote control 📱"),
            lx("يصبح الجوال أو التابلت جهاز تحكم للشاشة على الشبكة نفسها، مع زر «أكمل على الشاشة»", "Use the phone/tablet as a TV remote on the same network, plus «Continue on TV»"),
            { it.remote }, { f, v -> f.copy(remote = v) },
        ),
        LuxoFeatureSwitch(
            lx("حالة المسلسلات 📣", "Series status 📣"),
            lx("يصل إشعار عند تجديد مسلسل في المكتبة لموسم جديد أو إلغائه، أو حين تكون الحلقة القادمة ختام الموسم", "A notification when a library series is renewed, cancelled or its finale is next"),
            { it.seriesStatus }, { f, v -> f.copy(seriesStatus = v) },
        ),
        LuxoFeatureSwitch(
            lx("الإضافة إلى التقويم 📅", "Add to calendar 📅"),
            lx("في صفحة العد التنازلي: زر يضيف موعد الحلقة إلى تقويم الجهاز", "On the countdown page: add the episode date to the device calendar"),
            { it.calendarAdd }, { f, v -> f.copy(calendarAdd = v) },
        ),
        LuxoFeatureSwitch(
            lx("البحث بصورة 🖼️", "Search by image 🖼️"),
            lx("تُختار صورة أو لقطة شاشة، فيتعرّف رفيق موج على العمل ويعرضه", "Pick an image or screenshot; Mawj Companion names the title"),
            { it.imageSearch }, { f, v -> f.copy(imageSearch = v) },
        ),
        LuxoFeatureSwitch(
            lx("عجلة الاختيار 🎡", "Choice wheel 🎡"),
            lx("يختار كل فرد من العائلة عملًا، ثم تدور العجلة وتحسم ما يُشاهَد", "Everyone adds a title, the wheel decides"),
            { it.choiceWheel }, { f, v -> f.copy(choiceWheel = v) },
        ),
        LuxoFeatureSwitch(
            lx("ملف الأطفال 🧸", "Kids profile 🧸"),
            lx("عند تفعيله للملف الحالي لا تُفتح إلا الأعمال المناسبة للأطفال حسب التصنيف العمري، ويُطلب رمز لغيرها", "When on for this profile, only kid-rated titles open; others need a code"),
            { it.kidsProfile }, { f, v -> f.copy(kidsProfile = v) },
        ),
        LuxoFeatureSwitch(
            lx("بكرة الفيلم 🎞️", "Film reel 🎞️"),
            lx("عند سحب شريط الوقت: ٥ لقطات مثل بكرة فيلم مع الوقت والفرق واسم الفصل، والرفع فوق الشريط يبطّئ السحب للدقة، واهتزاز خفيف كل ١٠ ثواني. الإيقاف يرجّع تصميم نوفيو", "While scrubbing: five frames like a film strip with time, difference and chapter; lifting the finger slows the scrub; a light tick every 10 s. Off returns Nuvio's preview"),
            { it.filmReel }, { f, v -> f.copy(filmReel = v) },
        ),
        LuxoFeatureSwitch(
            lx("حفظ الصور ⬇", "Save images ⬇"),
            lx("زر في عارض الخلفيات والملصقات يحفظ الصورة بدقتها الأصلية في الاستوديو", "A button in the image viewer that saves the original to the gallery"),
            { it.saveImages }, { f, v -> f.copy(saveImages = v) },
        ),
        LuxoFeatureSwitch(
            lx("ألوان الصورة في المشغل 🎨", "Picture colours in the player 🎨"),
            lx("تعديلات جاهزة (ذكي، زاهي، طبيعي، سينما، إنقاذ HDR…) وتعديل يدوي للإضاءة والتباين والتشبع، للشاشات التي لا تدعم HDR", "Ready looks (smart, vivid, natural, cinema, HDR rescue…) plus manual brightness, contrast and saturation for screens without HDR"),
            { it.videoColors }, { f, v -> f.copy(videoColors = v) },
        ),
        LuxoFeatureSwitch(
            lx("منع تعليق الفيديو 🛟", "Freeze guard 🛟"),
            lx("لو الصورة وقفت والتحميل يلف وهو محمّل أصلاً (مثل بعد الترجيع)، يرجّعه يشتغل لحاله", "If the picture freezes with a spinner while the video is already loaded (e.g. after seeking back), it gets it playing again by itself"),
            { it.stallGuard }, { f, v -> f.copy(stallGuard = v) },
        ),
        LuxoFeatureSwitch(
            lx("الوسائط في صفحة العمل 🎞️", "Media on the details page 🎞️"),
            lx("كل الخلفيات والملصقات والشعارات من TMDB، كل أنواع الفيديو، والموسيقى التصويرية مع تشغيل مقاطع منها", "Every TMDB backdrop, poster and logo, every video kind, and the soundtrack with previews"),
            { it.mediaHub }, { f, v -> f.copy(mediaHub = v) },
        ),
        LuxoFeatureSwitch(
            lx("صفحة الممثل بتصميم موج 🎭", "Mawj actor page 🎭"),
            lx("صورة كاملة كبيرة، اشتهر بـ، أفضل المتعاونين، والأعمال بترتيب وفلتر تقييم والأفلام والمسلسلات منفصلة", "Big full photo, known for, top collaborators, and the filmography with sorting, a rating filter and movies / series apart"),
            { it.personPage }, { f, v -> f.copy(personPage = v) },
        ),
        LuxoFeatureSwitch(
            lx("ترجمة للعربي 🌐", "Arabic translation 🌐"),
            lx("تُترجم القصص والسير غير العربية، وتُكتب أسماء الممثلين بالحروف العربية (مرة واحدة ثم تُحفظ)", "Translates stories and biographies that aren't in Arabic and writes people's names in Arabic letters (once, then cached)"),
            { it.arabicTranslate }, { f, v -> f.copy(arabicTranslate = v) },
        ),
        LuxoFeatureSwitch(
            lx("تصميم موج الكامل ✨", "Full Mawj design ✨"),
            lx("كروت زجاجية وعناوين متدرجة ومفاتيح متوهجة في كل الصفحات. إيقافه يرجع شكل نوفيو", "Glass cards, gradient titles and glowing switches everywhere. Off returns the original look"),
            { it.luxoDesign }, { f, v -> f.copy(luxoDesign = v) },
        ),
        LuxoFeatureSwitch(
            lx("شريط موج Dock 🚀", "Mawj Dock bar 🚀"),
            lx("الشريط العائم الجديد: القسم المفتوح يتمدد بتدرج متوهج وحلقة ضوء عند التنقل", "The new floating bar: the open tab grows into a glowing pill with a ring of light"),
            { it.luxoDock }, { f, v -> f.copy(luxoDock = v) },
        ),
        LuxoFeatureSwitch(
            lx("صفحة الملف الشخصي بتصميم موج 🎟️", "Mawj profile page 🎟️"),
            lx("بطاقة موج Pass والقاعات بدل قائمة الإعدادات العادية", "The Mawj Pass and halls instead of the plain settings list"),
            { it.profileHub }, { f, v -> f.copy(profileHub = v) },
        ),
        LuxoFeatureSwitch(
            lx("لمعة البطاقة مع ميلان الجهاز", "Pass shine follows device tilt"),
            lx("اللمعة الهولوغرامية تتحرك لما يميل الجهاز", "The holographic shine moves as the device tilts"),
            { it.passTilt }, { f, v -> f.copy(passTilt = v) },
        ),
        LuxoFeatureSwitch(
            lx("قسم الأنمي 🌸", "Anime tab 🌸"),
            lx("تبويب مستقل لأقسام الأنمي من الإضافات مثل Anime Kitsu", "A separate tab for anime catalogs from addons like Anime Kitsu"),
            { it.animeSection }, { f, v -> f.copy(animeSection = v) },
        ),
        LuxoFeatureSwitch(
            lx("طابور الاستكشاف 🧭", "Discovery queue 🧭"),
            lx("كروت تُسحب يميناً للإعجاب ويساراً للتخطي، والمعجَب به ينحفظ في قائمة", "Swipe right to keep, left to skip; kept titles go to a list"),
            { it.discoveryQueue }, { f, v -> f.copy(discoveryQueue = v) },
        ),
        LuxoFeatureSwitch(
            lx("الاهتزاز الخفيف", "Haptics"),
            lx("لمسة اهتزاز عند السحب والتقييم والإضافة للقوائم", "A light tap when swiping, rating and saving"),
            { it.haptics }, { f, v -> f.copy(haptics = v) },
        ),
        LuxoFeatureSwitch(
            lx("ثيمات المواسم 🌙", "Seasonal themes 🌙"),
            lx("زينة وتهنئة في رمضان والعيدين واليوم الوطني ويوم التأسيس", "Decorations for Ramadan, both Eids, National Day and Founding Day"),
            { it.seasonalThemes }, { f, v -> f.copy(seasonalThemes = v) },
        ),
        LuxoFeatureSwitch(
            lx("الأوسمة 🏅", "Badges 🏅"),
            lx("إنجازات تنفتح مع المشاهدة في صفحة «ذوقي»", "Achievements that unlock as you watch, in My taste"),
            { it.achievements }, { f, v -> f.copy(achievements = v) },
        ),
        LuxoFeatureSwitch(
            lx("خريطة المشاهدة", "Watch map"),
            lx("مربعات آخر ستة أشهر، وكلما زادت المشاهدة صار المربع أغمق", "The last 6 months as squares, darker on busier days"),
            { it.heatmap }, { f, v -> f.copy(heatmap = v) },
        ),
        LuxoFeatureSwitch(
            lx("بطاقة المشاركة", "Share card"),
            lx("زر في صفحة العمل يصنع صورة أنيقة فيها البوستر والتقييم للستوري", "A button on a title page that makes a story-ready image"),
            { it.shareCard }, { f, v -> f.copy(shareCard = v) },
        ),
        LuxoFeatureSwitch(
            lx("ترتيب المصادر حسب الجودة", "Rank sources by quality"),
            lx("داخل كل إضافة: الدقة الأعلى والجاهز على خدمة التخزين (⚡) والنسخ النظيفة أولاً", "Within each addon: higher resolution, cached (⚡) and clean releases first"),
            { it.streamRanking }, { f, v -> f.copy(streamRanking = v) },
        ),
        LuxoFeatureSwitch(
            lx("إخفاء نسخ الكام", "Hide cam copies"),
            lx("يشيل نسخ CAM و TS المصوّرة من السينما", "Removes CAM and telesync copies"),
            { it.hideCamReleases }, { f, v -> f.copy(hideCamReleases = v) },
        ),
        LuxoFeatureSwitch(
            lx("لقطة شاشة في المشغل 📸", "Player screenshot 📸"),
            lx("زر في قائمة المشغل يحفظ المشهد في الصور", "A player menu item that saves the frame to your photos"),
            { it.playerScreenshot }, { f, v -> f.copy(playerScreenshot = v) },
        ),
        LuxoFeatureSwitch(
            lx("تكرار مقطع (A-B)", "A-B loop"),
            lx("تحديد بداية ونهاية مقطع ليتكرر تلقائياً", "Mark a start and end and it repeats"),
            { it.playerAbLoop }, { f, v -> f.copy(playerAbLoop = v) },
        ),
        LuxoFeatureSwitch(
            lx("إضاءة حول الفيديو", "Ambient glow"),
            lx("وهج خفيف على أطراف الشاشة بألوان المشهد", "A soft glow at the edges in the scene's colours"),
            { it.ambientGlow }, { f, v -> f.copy(ambientGlow = v) },
        ),
        LuxoFeatureSwitch(
            lx("العد التنازلي للحلقات ⏳", "Episode countdown ⏳"),
            lx("في الرئيسية، وصفحة كاملة مقسّمة: كيدراما، أجنبي، أنمي، وأقسام مخصصة", "On Home, plus a full page split into K-drama, international, anime and your own sections"),
            { it.countdown }, { f, v -> f.copy(countdown = v) },
        ),
        LuxoFeatureSwitch(
            lx("مذكراتي 📔", "My diary 📔"),
            lx("كل المشاهدات بالتاريخ مع التقييم والملاحظة، في صفحة «ذوقي»", "Everything you watched by date, in My taste"),
            { it.diary }, { f, v -> f.copy(diary = v) },
        ),
        LuxoFeatureSwitch(
            lx("تحدي الشهر 🎯", "Monthly challenge 🎯"),
            lx("هدف لعدد الأفلام أو الحلقات بالشهر مع حلقة تقدم ووسام", "A movies or episodes goal with a progress ring and a badge"),
            { it.challenge }, { f, v -> f.copy(challenge = v) },
        ),
        LuxoFeatureSwitch(
            lx("السنة في موج 🎬", "Your year in Mawj 🎬"),
            lx("ملخص السنة على شكل ستوريز قابلة للمشاركة", "Your year as shareable stories"),
            { it.wrapped }, { f, v -> f.copy(wrapped = v) },
        ),
        LuxoFeatureSwitch(
            lx("الإعلان كامل بدون قص", "Show the whole trailer"),
            lx("إعلان صفحة الفيلم يظهر كامل بدل ما يتكبّر ويقص نص الفيديو", "The title-page trailer shows in full instead of being zoomed and cropped"),
            { it.trailerFit }, { f, v -> f.copy(trailerFit = v) },
        ),
        LuxoFeatureSwitch(
            lx("خلفية الرئيسية تتحرك مع الميلان", "Home artwork follows tilt"),
            lx("تتحرك الصورة الكبيرة في الأعلى قليلاً مع ميلان الجهاز", "The big artwork drifts slightly as the device tilts"),
            { it.heroTilt }, { f, v -> f.copy(heroTilt = v) },
        ),
        LuxoFeatureSwitch(
            lx("ألوان حسب الوقت 🌅", "Time-of-day colours 🌅"),
            lx("تدفأ الإضاءة أعلى الشاشات وقت الغروب وتهدأ ليلاً", "The glow warms at sunset and cools at night"),
            { it.timeTint }, { f, v -> f.copy(timeTint = v) },
        ),
        LuxoFeatureSwitch(
            lx("استوديو الثيمات", "Theme studio"),
            lx("ألوان موج الجاهزة وتركيب ألوان خاصة ومشاركتها بكود", "Mawj palettes, your own mix and a shareable code"),
            { it.themeStudio }, { f, v -> f.copy(themeStudio = v) },
        ),
    )
    LuxoBlock(isTablet) { com.nuvio.app.features.luxo.LuxoGeminiKeyBlock() }
    if (features.eveningPick || features.watchMemories) {
        LuxoBlock(isTablet) {
            LuxoLabel(lx("موعد تنبيه المساء", "Evening notification time"))
            var hour by androidx.compose.runtime.remember { androidx.compose.runtime.mutableIntStateOf(com.nuvio.app.features.luxo.LuxoEvening.hour()) }
            androidx.compose.foundation.layout.FlowRow(horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
                listOf(18, 19, 20, 21, 22, 23).forEach { h ->
                    androidx.compose.material3.FilterChip(
                        selected = hour == h,
                        onClick = { hour = h; com.nuvio.app.features.luxo.LuxoEvening.setHour(h) },
                        label = { androidx.compose.material3.Text("${h - 12} م") },
                    )
                }
            }
        }
    }
    LuxoBlock(isTablet) {
        LuxoLabel(lx("شدة التوهج", "Glow strength"))
        androidx.compose.foundation.layout.Row(horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
            listOf(0 to lx("بدون", "None"), 1 to lx("هادئ", "Soft"), 2 to lx("قوي", "Strong")).forEach { (level, label) ->
                androidx.compose.material3.FilterChip(
                    selected = features.glowLevel == level,
                    onClick = { LuxoFeaturesRepository.update { it.copy(glowLevel = level) } },
                    label = { androidx.compose.material3.Text(label) },
                )
            }
        }
    }
    LuxoBlock(isTablet) {
        androidx.compose.foundation.layout.Row(horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
            androidx.compose.material3.FilterChip(
                selected = false,
                onClick = { com.nuvio.app.features.luxo.LuxoOverlays.traktDoctor = true },
                label = { androidx.compose.material3.Text(lx("🩺 فاحص Trakt", "🩺 Trakt doctor")) },
            )
            if (features.smartSource) {
                androidx.compose.material3.FilterChip(
                    selected = com.nuvio.app.features.luxo.LuxoSmartSource.rules.enabled,
                    onClick = { com.nuvio.app.features.luxo.LuxoOverlays.smartSource = true },
                    label = { androidx.compose.material3.Text(lx("🎯 المصدر الذكي", "🎯 Smart source")) },
                )
            }
            if (features.franchises) {
                androidx.compose.material3.FilterChip(
                    selected = false,
                    onClick = { com.nuvio.app.features.luxo.LuxoOverlays.franchise = "" },
                    label = { androidx.compose.material3.Text(lx("🎞️ السلاسل", "🎞️ Franchises")) },
                )
            }
        }
    }
    if (features.screensaver) {
        LuxoBlock(isTablet) {
            LuxoLabel(lx("تظهر شاشة التوقف بعد", "Screensaver after"))
            androidx.compose.foundation.layout.Row(horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
                listOf(2, 5, 10, 20).forEach { m ->
                    androidx.compose.material3.FilterChip(
                        selected = com.nuvio.app.features.luxo.LuxoIdle.delayMinutes == m,
                        onClick = { com.nuvio.app.features.luxo.LuxoIdle.setDelay(m) },
                        label = { androidx.compose.material3.Text(lx("$m دقائق", "$m min")) },
                    )
                }
                androidx.compose.material3.FilterChip(
                    selected = false,
                    onClick = { com.nuvio.app.features.luxo.LuxoIdle.showNow = true },
                    label = { androidx.compose.material3.Text(lx("معاينة", "Preview")) },
                )
            }
        }
    }
    SettingsGroupDivider(isTablet = isTablet)
    switches.forEachIndexed { index, item ->
        if (index > 0) SettingsGroupDivider(isTablet = isTablet)
        SettingsSwitchRow(
            title = item.title,
            description = item.description,
            checked = item.read(features),
            isTablet = isTablet,
            onCheckedChange = { value -> LuxoFeaturesRepository.update { item.write(it, value) } },
        )
    }
}
