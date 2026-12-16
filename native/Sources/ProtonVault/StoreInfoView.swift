import SwiftUI

struct StoreInfoView: View {
    let snapshot: StoreSnapshot?
    let loading: Bool
    let retry: () -> Void
    private let blue = Color(red: 0.10, green: 0.53, blue: 1)
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                Text("Steam store").font(.title2.weight(.semibold))
                Spacer(minLength: 8)
                Button(action: retry) {
                    if loading { ProgressView().controlSize(.small).frame(width: 65) }
                    else { Label("Refresh", systemImage: "arrow.clockwise") }
                }.buttonStyle(VaultActionStyle()).disabled(loading)
            }
            if let snapshot {
                let d = snapshot.details
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 175), spacing: 12)], alignment: .leading, spacing: 12) {
                    if let review = snapshot.overall { reviewCard(review) }
                    if let review = snapshot.recent { reviewCard(review) }
                    if let score = d?.metacritic?.score { criticCard(score) }
                    if let count = d?.recommendations?.total { recommendationCard(count) }
                }
                if snapshot.overall == nil {
                    Label("Steam review score unavailable", systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
                }
                if let d {
                    surface {
                        VStack(alignment: .leading, spacing: 15) {
                            Text("About").font(.headline)
                            if let description = d.short_description {
                                Text(description).font(.body).lineSpacing(5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                            }
                            if let genres = d.genres, !genres.isEmpty {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], alignment: .leading, spacing: 8) {
                                    ForEach(Array(Set(genres.map(\.description))).sorted(), id: \.self) { genre in
                                        Text(genre).font(.caption.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 7)
                                            .foregroundStyle(blue).background(blue.opacity(0.12), in: Capsule())
                                    }
                                }
                            }
                        }
                    }
                    surface {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Release details").font(.headline)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 175), spacing: 16, alignment: .leading)], alignment: .leading, spacing: 18) {
                                detail("Release date", d.release_date?.date, icon: "calendar")
                                detail("Developer", d.developers?.joined(separator: ", "), icon: "hammer")
                                detail("Publisher", d.publishers?.joined(separator: ", "), icon: "building.2")
                            }
                        }
                    }
                }
                HStack {
                    Text("Source: Steam").font(.caption)
                    Spacer()
                    Text("Updated " + snapshot.fetched.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                }.foregroundStyle(.secondary)
            } else if loading {
                surface { HStack { ProgressView().controlSize(.small); Text("Loading Steam store information…").foregroundStyle(.secondary) } }
            } else {
                surface { Label("Steam store information is unavailable. Local game details are still available below.", systemImage: "wifi.slash").foregroundStyle(.secondary) }
            }
        }
    }
    private func reviewCard(_ review: StoreReview) -> some View {
        let color: Color = review.percent >= 80 ? .green : review.percent >= 50 ? .orange : .red
        return surface {
            VStack(alignment: .leading, spacing: 10) {
                Label(review.scope, systemImage: "hand.thumbsup").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(String(review.percent) + "%").font(.system(size: 34, weight: .bold, design: .rounded)).foregroundStyle(color)
                Text(review.label).font(.callout.weight(.semibold))
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(color.opacity(0.15))
                        Capsule().fill(color).frame(width: proxy.size.width * CGFloat(max(0,min(review.percent,100))) / 100)
                    }
                }.frame(height: 5)
                Text(review.count.formatted() + " reviews").font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, minHeight: 105, alignment: .topLeading)
        }
    }
    private func criticCard(_ score: Int) -> some View {
        let color: Color = score >= 75 ? .green : score >= 50 ? .orange : .red
        return surface {
            VStack(alignment: .leading, spacing: 10) {
                Label("Critic score", systemImage: "chart.bar").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(String(score)).font(.system(size: 34, weight: .bold, design: .rounded)).foregroundStyle(color)
                    Text("/100").font(.caption).foregroundStyle(.secondary)
                }
                Text("Metacritic").font(.callout.weight(.semibold))
                ProgressView(value: Double(max(0,min(score,100))), total: 100).tint(color)
            }.frame(maxWidth: .infinity, minHeight: 105, alignment: .topLeading)
        }
    }
    private func recommendationCard(_ count: Int) -> some View {
        surface {
            VStack(alignment: .leading, spacing: 10) {
                Label("Recommendations", systemImage: "person.2").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(count.formatted()).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(blue).lineLimit(1).minimumScaleFactor(0.7)
                Text("Steam recommendations").font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, minHeight: 105, alignment: .topLeading)
        }
    }
    private func detail(_ name: String, _ value: String?, icon: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(blue).frame(width: 32, height: 32)
                .background(blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.caption).foregroundStyle(.secondary)
                Text(value?.isEmpty == false ? value! : "Unavailable").font(.callout.weight(.medium)).textSelection(.enabled)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func surface<C: View>(@ViewBuilder content: () -> C) -> some View {
        content().padding(17).frame(maxWidth: .infinity, alignment: .leading)
            .background(VaultTheme.surface, in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color.primary.opacity(0.09)))
    }
}
