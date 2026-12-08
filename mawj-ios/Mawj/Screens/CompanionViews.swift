import SwiftUI

/// «رفيق موج» on the title page: ready questions (each behind its own switch) and a free question,
/// answered by Gemini without spoilers unless the spoiler is asked for and confirmed.
struct CompanionCard: View {
    let meta: MetaPreview
    @Environment(Store.self) private var store
    @Environment(\.mawj) private var p
    @State private var question = ""
    @State private var answer: CompanionAnswer?
    @State private var confirmEnding = false
    @State private var speech = MawjSpeech.shared

    private struct Preset: Identifiable {
        let feature: Feature
        let label: String
        let symbol: String
        var id: String { feature.rawValue }
    }

    private var presets: [Preset] {
        [
            Preset(feature: .trivia, label: "هل تعلم؟", symbol: "lightbulb"),
            Preset(feature: .characterGuide, label: "دليل الشخصيات", symbol: "person.3"),
            Preset(feature: .parentsGuide, label: "دليل المحتوى للأهل", symbol: "figure.and.child.holdinghands"),
            Preset(feature: .soundtrack, label: "الموسيقى التصويرية", symbol: "music.note"),
            Preset(feature: .filmingLocations, label: "مواقع التصوير", symbol: "mappin.and.ellipse"),
            Preset(feature: .bookVsScreen, label: "بين الرواية والشاشة", symbol: "book"),
            Preset(feature: .endingExplained, label: "شرح النهاية", symbol: "film"),
        ].filter { store.feature($0.feature) }
    }

    var body: some View {
        if Gemini.available {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(p.accent)
                    Text("رفيق موج").font(MawjFont.title(22)).foregroundStyle(p.ink)
                }
                if store.feature(.companion) {
                    HStack(spacing: 8) {
                        TextField("سؤال عن العمل بلا حرق", text: $question)
                            .font(MawjFont.body(14)).foregroundStyle(p.ink)
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(Color(hex: 0x0D1620), in: Capsule())
                            .overlay(Capsule().stroke(p.accent.opacity(0.18), lineWidth: 1))
                            .submitLabel(.send)
                            .onSubmit(sendQuestion)
                        if store.feature(.companionVoice) {
                            // «التحدث مع الرفيق»: the question by voice.
                            Button { Task { await listen() } } label: {
                                Image(systemName: speech.listening ? "waveform" : "mic.fill").font(.body.weight(.bold))
                                    .foregroundStyle(speech.listening ? p.onAccent : p.accent)
                                    .frame(width: 44, height: 44)
                                    .background(speech.listening ? AnyShapeStyle(p.accent) : AnyShapeStyle(Color(hex: 0x0D1620)), in: Circle())
                                    .symbolEffect(.variableColor.iterative, isActive: speech.listening)
                            }
                            .accessibilityLabel(speech.listening ? "إيقاف الاستماع" : "سؤال بالصوت")
                        }
                        Button(action: sendQuestion) {
                            Image(systemName: "arrow.up").font(.body.weight(.bold)).foregroundStyle(p.onAccent)
                                .frame(width: 44, height: 44).background(p.accent, in: Circle())
                        }
                        .accessibilityLabel("إرسال")
                        .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(presets) { pr in
                            Button {
                                if pr.feature == .endingExplained { confirmEnding = true } else { run(pr.feature, pr.label) }
                            } label: {
                                Label(pr.label, systemImage: pr.symbol).font(MawjFont.body(13)).foregroundStyle(p.ink)
                                    .padding(.horizontal, 14).frame(minHeight: 40)
                                    .background(Color(hex: 0x0D1620), in: Capsule())
                                    .overlay(Capsule().stroke(p.accent.opacity(0.22), lineWidth: 1))
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .alert("شرح النهاية يكشف أحداث العمل كاملة.", isPresented: $confirmEnding) {
                Button("عرض الشرح") { run(.endingExplained, "شرح النهاية") }
                Button("إلغاء", role: .cancel) {}
            }
            .sheet(item: $answer) { a in
                CompanionAnswerSheet(answer: a, voice: store.feature(.companionVoice)).environment(\.mawj, p)
                    .presentationDetents([.medium, .large])
                    .presentationBackground(Color(hex: 0x0B1520))
            }
        }
    }

    private var who: String {
        let kind = meta.isSeries ? "المسلسل" : "الفيلم"
        return "\(kind) «\(meta.name)»\(meta.year.map { " (\($0))" } ?? "")"
    }

    private var watchedUpTo: String? {
        guard meta.isSeries, let p = store.progress.first(where: { $0.meta.id == meta.id }), p.season > 0 else { return nil }
        return "الموسم \(p.season) الحلقة \(p.episode)"
    }

    private func listen() async {
        if speech.listening { speech.stop(); return }
        if let problem = await speech.start(done: { t in
            question = t
            if !t.trimmingCharacters(in: .whitespaces).isEmpty { sendQuestion() }
        }) { question = problem }
    }

    private func sendQuestion() {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        question = ""
        let prompt = "أنت رفيق مشاهدة في تطبيق موج. أجب بالعربية الفصحى باختصار ودون كشف أي أحداث مهمة (بلا حرق) عن سؤال حول \(who)\(watchedUpTo.map { "، والمشاهدة وصلت إلى \($0)" } ?? ""). السؤال: \(q)"
        answer = CompanionAnswer(title: q, prompt: prompt)
    }

    private func run(_ f: Feature, _ label: String) {
        let base = "أجب بالعربية الفصحى بنقاط قصيرة واضحة، عن \(who)."
        let prompt: String
        switch f {
        case .trivia: prompt = "\(base) اذكر ٦ معلومات موثوقة من خلف الكواليس، بلا حرق للأحداث."
        case .characterGuide:
            prompt = "\(base) اذكر الشخصيات الرئيسية ومن يؤدي كل شخصية مع سطر تعريفي لكل منها، دون كشف أي حدث بعد \(watchedUpTo ?? "بداية العمل")."
        case .parentsGuide: prompt = "\(base) قدّم دليل محتوى للأهل: التصنيف العمري، ومستوى العنف، والألفاظ، والمشاهد غير اللائقة، والمخيف، كل بند بدرجة (لا يوجد، خفيف، متوسط، شديد) مع جملة توضيح بلا حرق."
        case .soundtrack: prompt = "\(base) اذكر أبرز الأغاني والمقطوعات في العمل: اسم الأغنية والمؤدي ومتى تُسمع تقريباً، بلا حرق."
        case .filmingLocations: prompt = "\(base) اذكر أماكن التصوير الحقيقية: اسم المكان والمدينة والدولة وما صُوّر فيه."
        case .bookVsScreen: prompt = "\(base) إن كان مقتبساً من كتاب فاذكر الكتاب ومؤلفه وأهم الفروق بين الكتاب والعمل، وإن لم يكن مقتبساً فقل ذلك في سطر."
        case .endingExplained: prompt = "\(base) اشرح النهاية ومعناها بوضوح (يُسمح بالحرق هنا)."
        default: prompt = base
        }
        answer = CompanionAnswer(title: label, prompt: prompt)
    }
}

struct CompanionAnswer: Identifiable {
    let id = UUID()
    let title: String
    let prompt: String
    var image: UIImage? = nil
}

struct CompanionAnswerSheet: View {
    let answer: CompanionAnswer
    var voice: Bool = false
    @Environment(\.mawj) private var p
    @State private var text: String?
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(p.accent)
                    Text(answer.title).font(MawjFont.title(22)).foregroundStyle(.white)
                    Spacer()
                    if voice, let text {
                        Button { MawjVoice.speak(text) } label: {
                            Image(systemName: "speaker.wave.2.fill").foregroundStyle(p.accent).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("قراءة الإجابة")
                    }
                }
                .padding(.top, 22)
                if let text {
                    Text(LocalizedStringKey(text)).font(MawjFont.body(15)).foregroundStyle(.white.opacity(0.9)).lineSpacing(6)
                        .textSelection(.enabled)
                } else if let failure {
                    Text(failure).font(MawjFont.body(14)).foregroundStyle(.white.opacity(0.8))
                    GoldButton(title: "إعادة المحاولة", symbol: "arrow.clockwise") { Task { await load() } }
                } else {
                    HStack(spacing: 10) {
                        MawjLoader()
                        Text("يُجهَّز الرد…").font(MawjFont.body(14)).foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 30)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task { await load() }
        .onDisappear { MawjVoice.stop() }
    }

    private func load() async {
        failure = nil
        switch await Gemini.ask(answer.prompt, image: answer.image) {
        case .success(let t): text = t
        case .failure(let f): failure = Gemini.describe(f)
        }
    }
}
