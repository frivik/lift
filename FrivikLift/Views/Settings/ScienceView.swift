import SwiftUI

struct ScienceView: View {
    private struct Topic: Identifiable {
        let id = UUID()
        let symbol: String
        let title: LocalizedStringResource
        let body: LocalizedStringResource
        let inApp: LocalizedStringResource
    }

    private let topics: [Topic] = [
        Topic(
            symbol: "arrow.up.right",
            title: "Progressive overload: double progression",
            body: "Muscles adapt to the demands you place on them, so the load or reps have to go up over time. The American College of Sports Medicine recommends raising the load by about 2–10 % once you can do more reps than your target (ACSM, 2009).",
            inApp: "You work within a rep range. When every working set reaches the top of the range, Frivik Lift adds about 2.5 % (at least one weight step for that equipment: plates, dumbbells, machines and kettlebells each have their own step) and you start again at the bottom of the range. Until then it asks you to add reps at the same weight."
        ),
        Topic(
            symbol: "gauge.with.dots.needle.67percent",
            title: "Effort: train close to failure",
            body: "Muscle growth tends to increase as sets get closer to failure, while strength gains are less sensitive to it (Robinson et al., 2024). Going all the way to failure on every set is not required for growth (Refalo et al., 2023). Reps in reserve (RIR) is a validated way to rate effort (Zourdos et al., 2016).",
            inApp: "Log RIR optionally on each set and Frivik Lift sizes its advice by it. Sets to failure at the top of the range get the smallest possible jump; sets 3+ reps short of failure get a bigger one (about 5 %) or a goal of two extra reps; 4+ reps in reserve raises the weight before you reach the top of the range. Aim for roughly 0–3 RIR on working sets."
        ),
        Topic(
            symbol: "chart.bar.fill",
            title: "Volume: weekly sets per muscle",
            body: "Weekly volume is a key driver of muscle growth. Doing 10 or more weekly sets per muscle produced more growth than fewer sets (Schoenfeld, Ogborn & Krieger, 2017). Newer meta-regressions suggest gains keep rising with more volume, with diminishing returns (Pelland et al., 2024).",
            inApp: "The Progress tab counts your working sets per muscle over the last 7 days and marks the 10–20 set range. Sets count fully for the primary muscle and as half a set for each secondary muscle (fractional counting)."
        ),
        Topic(
            symbol: "scalemass",
            title: "Load and rep ranges",
            body: "Light and heavy loads build similar amounts of muscle when sets are taken close to failure, while heavier loads build more maximal strength (Schoenfeld et al., 2017).",
            inApp: "Defaults: 6–10 reps for compound lifts, 10–15 for isolation, 8–15 for bodyweight and 6–12 for assisted exercises. You can change these globally in Settings or per exercise."
        ),
        Topic(
            symbol: "calendar",
            title: "Frequency",
            body: "Training a muscle at least twice a week was associated with more growth than once a week (Schoenfeld, Ogborn & Krieger, 2016). When weekly volume is equal, frequency matters much less (Schoenfeld, Grgic & Krieger, 2019). Its main benefit is spreading volume so each session stays high-quality.",
            inApp: "Use the weekly sets chart to spread your volume over two or more sessions per muscle."
        ),
        Topic(
            symbol: "timer",
            title: "Rest between sets",
            body: "Three-minute rests produced more strength and muscle growth than one-minute rests in trained men (Schoenfeld et al., 2016). A 2024 meta-analysis found a small benefit to resting longer than 60 seconds, with little extra benefit beyond about 90 seconds (Singer et al., 2024).",
            inApp: "The rest timer defaults to 2:30 for compound lifts and 1:30 for isolation lifts. You can change both in Settings."
        ),
        Topic(
            symbol: "arrow.down.right",
            title: "Plateaus and deloads",
            body: "Research on deloads is limited and mostly based on coach experience and expert consensus. A short, planned drop in load is a common, low-risk way to manage fatigue and restart progress.",
            inApp: "If you miss the bottom of your rep range twice in a row at the same weight, Frivik Lift suggests about 5 % less. If your estimated 1RM doesn't improve over 3 sessions at the same weight, it suggests a deload of about 10 %."
        ),
        Topic(
            symbol: "figure.play",
            title: "Bodyweight and assisted exercises",
            body: "In bodyweight exercises you lift part of your own body. In a standard push-up the hands support about 64 % of body weight; with knees down about 49 %, with hands raised about 41–55 %, and with feet raised about 70–74 % (Ebben et al., 2011). Pull-ups and dips lift close to your whole body weight. On an assisted machine, the load is your body weight minus the assistance.",
            inApp: "Bodyweight exercises count your body weight × that share plus any added weight; assisted exercises count body weight × share minus the assistance. That makes estimated 1RM, volume and records comparable to weighted lifts. Progress on assisted exercises means less assistance; at zero, Frivik Lift suggests switching to the unassisted version. Log your body weight in Settings; each set remembers the body weight it was done at."
        ),
        Topic(
            symbol: "link",
            title: "Supersets",
            body: "Doing two exercises back to back (a superset) shortens sessions while keeping the work done similar, but it feels harder and causes more fatigue (Weakley et al., 2017). Pairing exercises for different muscles, such as a press with a row, avoids tiring the same muscle twice.",
            inApp: "Link exercises into a superset in a routine or during a workout. The rest timer starts only after the last exercise of each round."
        ),
        Topic(
            symbol: "flame",
            title: "Warm-up sets",
            body: "A few progressively heavier sets with low reps prepare you for the working weight without adding much fatigue. This is standard practice; there is little research on exact warm-up schemes.",
            inApp: "\"Add Warm-up Sets\" builds a ramp to your first working weight: the empty bar, then about 40 %, 60 % and 80 % with 8, 5 and 3 reps (two lighter sets for isolation exercises), rounded down to your weight step. Warm-ups don't count toward volume or records."
        ),
        Topic(
            symbol: "function",
            title: "Estimated one-rep max",
            body: "The Epley formula (1RM ≈ weight × (1 + reps ÷ 30)) lets you compare sets with different rep counts. Like all such formulas, it is most accurate for sets of roughly 10 reps or fewer.",
            inApp: "Used for the strength charts, PR detection and plateau detection. It is never used to prescribe a percentage-based load."
        ),
    ]

    // Citations stay in their original (English) form.
    private let references: [String] = [
        "American College of Sports Medicine (2009). Progression models in resistance training for healthy adults. Medicine & Science in Sports & Exercise, 41(3), 687–708.",
        "Ebben, W. P., et al. (2011). Kinetic analysis of several variations of push-ups. Journal of Strength and Conditioning Research, 25(10), 2891–2894.",
        "Epley, B. (1985). Poundage chart. Boyd Epley Workout. Lincoln, NE.",
        "Pelland, J. C., et al. (2024). The resistance training dose-response: meta-regressions exploring the effects of weekly volume and frequency on muscle hypertrophy and strength gain. SportRxiv (preprint).",
        "Refalo, M. C., et al. (2023). Influence of resistance training proximity-to-failure on skeletal muscle hypertrophy: a systematic review with meta-analysis. Sports Medicine, 53.",
        "Robinson, Z. P., et al. (2024). Exploring the dose–response relationship between estimated resistance training proximity to failure, strength gain, and muscle hypertrophy. Sports Medicine, 54.",
        "Schoenfeld, B. J., Grgic, J., & Krieger, J. (2019). How many times per week should a muscle be trained to maximize muscle hypertrophy? Journal of Sports Sciences, 37(11), 1286–1295.",
        "Schoenfeld, B. J., Grgic, J., Ogborn, D., & Krieger, J. W. (2017). Strength and hypertrophy adaptations between low- vs. high-load resistance training. Journal of Strength and Conditioning Research, 31(12), 3508–3523.",
        "Schoenfeld, B. J., Ogborn, D., & Krieger, J. W. (2016). Effects of resistance training frequency on measures of muscle hypertrophy. Sports Medicine, 46(11), 1689–1697.",
        "Schoenfeld, B. J., Ogborn, D., & Krieger, J. W. (2017). Dose-response relationship between weekly resistance training volume and increases in muscle mass. Journal of Sports Sciences, 35(11), 1073–1082.",
        "Schoenfeld, B. J., et al. (2016). Longer interset rest periods enhance muscle strength and hypertrophy in resistance-trained men. Journal of Strength and Conditioning Research, 30(7), 1805–1812.",
        "Singer, A., et al. (2024). Give it a rest: a systematic review with Bayesian meta-analysis on the effect of inter-set rest interval duration on muscle hypertrophy. Frontiers in Sports and Active Living, 6.",
        "Weakley, J. J. S., et al. (2017). The effects of traditional, superset, and tri-set resistance training structures on perceived intensity and physiological responses. European Journal of Applied Physiology, 117(9), 1877–1889.",
        "Zourdos, M. C., et al. (2016). Novel resistance training–specific rating of perceived exertion scale measuring repetitions in reserve. Journal of Strength and Conditioning Research, 30(1), 267–275.",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Frivik Lift's recommendations follow published resistance-training research. They are guidelines, not medical advice. Listen to your body, and stop if something hurts.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                ForEach(topics) { topic in
                    VStack(alignment: .leading, spacing: 10) {
                        Label { Text(topic.title) } icon: { Image(systemName: topic.symbol) }
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(topic.body)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("In Frivik Lift")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                                .textCase(.uppercase)
                            Text(topic.inApp)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .card()
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("References")
                        .font(.headline)
                    ForEach(references, id: \.self) { reference in
                        Text(verbatim: reference)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .card()
            }
            .padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("The Science")
        .navigationBarTitleDisplayMode(.inline)
    }
}
