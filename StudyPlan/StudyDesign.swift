import SwiftUI

struct StudyQuickAction: View {
    let title: String
    let subtitle: String
    let icon: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: icon).font(.title3.weight(.semibold)).foregroundStyle(Brand.accent)
                    .frame(width: 38, height: 38).background(Brand.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.04)))
        }.buttonStyle(.plain).accessibilityElement(children: .combine)
    }
}

struct StudyTodayHeader: View {
    var name: String
    var day: Date
    var studied: Int
    var remaining: Int
    var tasks: Int
    private var progress: Double { Double(studied) / Double(max(1, studied + remaining)) }
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 12) {
                Image(systemName: "book.closed.fill")
                    .font(.title3).foregroundStyle(Brand.ink)
                    .frame(width: 46, height: 46).background(.white, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(name.isEmpty ? "Welcome back" : "Hello, \(name)")
                        .font(.headline)
                    Text(day.formatted(.dateTime.weekday(.wide).month().day()))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("A little focus.\nReal progress.")
                            .font(.largeTitle.weight(.bold)).tracking(-1)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(remaining == 0 ? "Your plan has room to breathe." : "\(minutesLabel(remaining)) left in today's plan.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "sparkles").font(.title)
                        .foregroundStyle(Brand.coral).padding(12)
                        .background(Brand.lavender.opacity(0.3), in: RoundedRectangle(cornerRadius: 20))
                        .accessibilityHidden(true)
                }
                ProgressView(value: min(1, max(0, progress))).tint(Brand.coral)
                    .accessibilityLabel("Study progress")
                    .accessibilityValue("\(studied) minutes recorded")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 24) { metrics }
                    VStack(alignment: .leading, spacing: 12) { metrics }
                }
            }.padding(22)
                .background(Brand.surface, in: RoundedRectangle(cornerRadius: 28))
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .topTrailing) {
                UnevenRoundedRectangle(bottomLeadingRadius: 52, bottomTrailingRadius: 12)
                    .fill(Brand.lavender.opacity(0.65)).frame(width: 130, height: 45)
                    .accessibilityHidden(true)
            }
    }
    @ViewBuilder private var metrics: some View {
        VStack(alignment: .leading, spacing: 3) { Text(minutesLabel(studied)).font(.title3.bold()); Text("Recorded").font(.caption).foregroundStyle(.secondary) }
        VStack(alignment: .leading, spacing: 3) { Text(minutesLabel(remaining)).font(.title3.bold()); Text("Remaining").font(.caption).foregroundStyle(.secondary) }
        VStack(alignment: .leading, spacing: 3) { Text("\(tasks)").font(.title3.bold()); Text("Open tasks").font(.caption).foregroundStyle(.secondary) }
    }
}

struct StudyScreenIntro: View {
    let icon: String
    let title: String
    let detail: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.title2).foregroundStyle(Brand.accent).frame(width: 46, height: 46)
                .background(Brand.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.title2.bold())
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 8).accessibilityElement(children: .combine)
    }
}

// A compact, labeled dock keeps every destination available during a session.
struct StudyNavigationBar: View {
    @Binding var selection: Int
    @Environment(\.dynamicTypeSize) private var typeSize
    private let titles = ["Today", "Calendar", "Assistant", "Schedule", "Settings"]
    private let icons = ["square.grid.2x2", "calendar", "sparkles", "slider.horizontal.3", "gearshape"]

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                ScrollView(.horizontal) { dock }.scrollIndicators(.hidden)
            } else {
                dock
            }
        }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 4)
            .background(Brand.background)
    }

    private var dock: some View {
        HStack(spacing: 4) {
            ForEach(0..<titles.count, id: \.self) { index in
                Button { selection = index } label: {
                    VStack(spacing: 5) {
                        Image(systemName: icons[index]).font(.system(size: 18, weight: .medium))
                        Text(titles[index]).font(.caption2.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(minWidth: typeSize.isAccessibilitySize ? 110 : nil, maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? 76 : 54)
                    .foregroundStyle(selection == index ? Color.black : Color.white)
                    .background(selection == index ? Color(red: 1, green: 0.62, blue: 0.40) : .clear,
                                in: RoundedRectangle(cornerRadius: 23))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(titles[index])
                .accessibilityAddTraits(selection == index ? .isSelected : [])
            }
        }.padding(6)
            .background(Color(red: 0.06, green: 0.06, blue: 0.08), in: RoundedRectangle(cornerRadius: 30))
    }
}
