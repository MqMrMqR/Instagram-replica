import SwiftUI

struct DashboardScreen: View {
    let username: String
    @EnvironmentObject private var accounts: AccountStore
    @ObservedObject private var studio = PreviewStudio.shared
    private var report: DashboardSettings {
        studio.preferences(username).dashboard ?? .initial(followers: studio.followerNumber(username, accounts: accounts), posts: studio.posts(at: "profile", username: username))
    }
    var body: some View {
        VStack(spacing: 0) {
            PreviewBackHeader(title: "Your dashboard") {
                NavigationLink { DashboardEditor(username: username) } label: {
                    InstagramIcon(symbol: "gearshape", size: 24).frame(width: 44, height: 44).background(.ultraThinMaterial, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel("Dashboard settings")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Insights").font(.system(size: 16, weight: .bold))
                        Spacer()
                        Text(DashboardStyle.dateRange(report)).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
                    }.padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 13)
                    insightRow("Views", report.views)
                    insightRow("New followers", report.newFollowers)
                    insightRow("Content you shared", report.contentShared)
                    Divider().overlay(Palette.surface).padding(.top, 12)
                    HStack {
                        Text("Your tools").font(.system(size: 16, weight: .bold))
                        Spacer()
                        NavigationLink("See all") { DashboardToolsScreen(username: username) }.foregroundStyle(DashboardStyle.blue)
                    }.padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 12)
                    ForEach(DashboardTool.items) { tool in
                        NavigationLink { DashboardToolScreen(tool: tool, username: username) } label: { DashboardToolRow(tool: tool) }.buttonStyle(.plain)
                    }
                    Divider().overlay(Palette.surface).padding(.top, 16)
                    Text("Monetization").font(.system(size: 16, weight: .bold)).padding(16)
                    NavigationLink { DashboardToolScreen(tool: .monetization, username: username) } label: { DashboardToolRow(tool: .monetization) }.buttonStyle(.plain)
                    Divider().overlay(Palette.surface).padding(.vertical, 20)
                    Text("Tips and resources").font(.system(size: 16, weight: .bold)).padding(.horizontal, 16)
                    NavigationLink { DashboardToolScreen(tool: .practices, username: username) } label: {
                        Text("Explore ways to grow your account").foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading).padding(16)
                    }.buttonStyle(.plain)
                }.padding(.bottom, 24)
            }.scrollIndicators(.hidden)
        }.background(Palette.background).foregroundStyle(.white).toolbar(.hidden, for: .navigationBar).nativeSwipeBack()
    }
    private func insightRow(_ title: String, _ value: Int) -> some View {
        NavigationLink { InsightsScreen(username: username) } label: {
            HStack(spacing: 12) {
                Text(title)
                Spacer()
                Text(FeedNumber.compact(value))
                Image(systemName: "chevron.right").foregroundStyle(Palette.muted)
            }.font(.system(size: 16)).frame(minHeight: 47).padding(.horizontal, 16).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct InsightsScreen: View {
    let username: String
    @EnvironmentObject private var accounts: AccountStore
    @EnvironmentObject private var social: PreviewSocialStore
    @ObservedObject private var studio = PreviewStudio.shared
    @State private var tab = "Overview"
    @State private var period = 30
    @State private var contentPeriod = 0
    @State private var metric = "Views"
    @State private var interaction = "All"
    @State private var contentType = "All content"
    @State private var sort = "Latest"
    @State private var growth = "Overall"
    @State private var location = "Countries"
    @State private var weekday = 0
    @State private var selectedPost: DemoPost?
    private var report: DashboardSettings {
        studio.preferences(username).dashboard ?? .initial(followers: studio.followerNumber(username, accounts: accounts), posts: studio.posts(at: "profile", username: username))
    }
    private var posts: [StudioPost] {
        let visible = studio.visiblePosts.map { post in
            var item = post
            if !item.usesCustomCommentCount { item.comments = social.automaticCommentCount(for: post) }
            return item
        }
        return report.contentPosts(visible, username: username, type: contentType, sort: sort, period: contentPeriod)
    }
    var body: some View {
        VStack(spacing: 0) {
            PreviewBackHeader(title: "Insights") { Color.clear }
            HStack(spacing: 0) {
                ForEach(["Overview", "Content", "Audience"], id: \.self) { value in
                    Button { tab = value; KeyboardDismissal.dismiss() } label: {
                        Text(value).font(.system(size: 14, weight: .semibold)).foregroundStyle(tab == value ? .white : Palette.muted)
                            .frame(maxWidth: .infinity).frame(height: 46)
                            .overlay(alignment: .bottom) { Rectangle().fill(tab == value ? .white : .clear).frame(height: 2).padding(.horizontal, 18) }
                    }.buttonStyle(.plain)
                }
            }.overlay(alignment: .bottom) { Rectangle().fill(Palette.surface.opacity(0.5)).frame(height: 0.5) }
            ScrollView {
                Group {
                    switch tab {
                    case "Content": content
                    case "Audience": audience
                    default: overview
                    }
                }.padding(.top, 24).padding(.bottom, 36)
            }.id(tab).scrollIndicators(.hidden)
        }.background(Palette.background).foregroundStyle(.white).toolbar(.hidden, for: .navigationBar).nativeSwipeBack()
            .onAppear { period = report.periodDays }
            .fullScreenCover(item: $selectedPost) { ExplorePostDetail(post: $0) }
    }
    private var periodMenu: some View {
        Menu {
            if tab == "Content" { Button("All time") { contentPeriod = 0 } }
            ForEach(DashboardSettings.periods, id: \.self) { days in
                Button("\(days) days") { if tab == "Content" { contentPeriod = days } else { period = days } }
            }
        } label: {
            HStack(spacing: 5) {
                Text(tab == "Content" && contentPeriod == 0 ? "All time" : "\(tab == "Content" ? contentPeriod : period) days")
                Image(systemName: "chevron.down").font(.system(size: 12))
            }.font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
        }
    }
    private func periodCount(_ value: Int) -> Int { Int(min(Double(DashboardSettings.maximumCount), (Double(value) * Double(period) / Double(report.periodDays)).rounded())) }
    private var overview: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("All content").font(.system(size: 20, weight: .bold)); Spacer(); periodMenu }.padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    metricCard("Views", periodCount(report.views))
                    metricCard("Net followers", periodCount(report.newFollowers) - periodCount(report.unfollows))
                    metricCard("Interactions", periodCount(report.interactions))
                }.padding(.horizontal, 16).padding(.vertical, 12)
            }
            if metric != "Net followers" {
                let percent = metric == "Views" ? report.followerViewsPercent : report.followerInteractionsPercent
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(DashboardStyle.percent(percent)) followers")
                    Text("\(DashboardStyle.percent(100 - percent)) non-followers")
                }.font(.system(size: 14)).padding(.horizontal, 16).padding(.top, 4)
            }
            DashboardLineChart(values: chartValues(metric), start: rangeStart, end: report.endDate)
                .frame(height: 196).padding(.horizontal, 24).padding(.top, 42).padding(.bottom, 24)
            Rectangle().fill(Palette.surface).frame(height: 6)
            VStack(alignment: .leading, spacing: 18) {
                infoHeading("Views by content type")
                HStack { Text("Viewers").fontWeight(.semibold); Spacer(); Text(periodCount(report.viewers).formatted()).fontWeight(.semibold) }
                Divider().overlay(Palette.surface)
                legend()
                ForEach(report.breakdown) { entry in
                    DashboardBar(label: entry.id, value: Double(periodCount(entry.views)), maximum: Double(max(1, periodCount(report.views))), valueLabel: FeedNumber.compact(periodCount(entry.views)), firstShare: report.followerViewsPercent)
                }
                infoHeading("Interactions by content type").padding(.top, 24)
                DashboardChips(values: ["All", "Likes", "Comments", "Reposts", "Shares", "Saves"], selection: $interaction)
                legend()
                ForEach(report.breakdown) { entry in
                    let value = periodCount(entry.value(interaction))
                    DashboardBar(label: entry.id, value: Double(value), maximum: Double(max(1, periodCount(report.breakdown.map { $0.value(interaction) }.reduce(0, +)))), valueLabel: FeedNumber.compact(value), firstShare: report.followerInteractionsPercent)
                }
                infoHeading("Profile activity").padding(.top, 24)
                activityRow("Profile visits", "person.crop.circle", report.profileVisits)
                activityRow("Bio link taps", "arrow.up.right.square", report.bioLinkTaps)
                activityRow("Business address taps", "storefront", report.businessAddressTaps)
            }.font(.system(size: 14)).padding(.horizontal, 16).padding(.top, 38)
        }
    }
    private func metricCard(_ title: String, _ value: Int) -> some View {
        Button { metric = title } label: {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
                Text(value.formatted()).font(.system(size: 21, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }.frame(width: 117, alignment: .leading).padding(16).background(Palette.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(metric == title ? .white : .clear, lineWidth: 2))
        }.buttonStyle(.plain)
    }
    private func activityRow(_ title: String, _ symbol: String, _ count: Int) -> some View {
        HStack(spacing: 16) {
            Image(systemName: symbol).font(.system(size: 23)).frame(width: 48, height: 48).background(Palette.surface, in: Circle())
            Text(title).fontWeight(.semibold); Spacer(); Text(FeedNumber.compact(periodCount(count))).fontWeight(.semibold)
        }.padding(.vertical, 9)
    }
    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Menu {
                    ForEach(["All content", "Posts", "Reels", "Stories"], id: \.self) { value in Button(value) { contentType = value } }
                } label: { HStack(spacing: 5) { Text(contentType); Image(systemName: "chevron.down").font(.system(size: 14)) }.font(.system(size: 20, weight: .bold)) }
                Spacer(); periodMenu
            }.padding(.horizontal, 16)
            DashboardChips(values: ["Latest", "Views", "Viewers", "Follows", "Likes", "Comments", "Reposts", "Shares", "Saves"], selection: $sort).padding(.leading, 16)
            if posts.isEmpty {
                VStack(spacing: 18) {
                    Image(systemName: "photo.on.rectangle.angled").font(.system(size: 26)).frame(width: 74, height: 74).background(Palette.surface, in: Circle())
                    Text("No content available").font(.system(size: 16, weight: .bold))
                    Text("When you share content during this time period, you'll see it here.").font(.system(size: 14)).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, 32)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
                    ForEach(posts) { post in
                        Button { selectedPost = studio.demo(post) } label: {
                            MediaThumbnail(content: studio.content(post.mediaIDs.first ?? "photo1")).aspectRatio(0.75, contentMode: .fit)
                                .overlay(alignment: .topTrailing) { Image(systemName: post.type == "reel" ? "play.fill" : "photo").font(.system(size: 13)).padding(8).shadow(radius: 3) }
                                .overlay(alignment: .bottomLeading) {
                                    Text(contentValue(post)).font(.system(size: 13, weight: .semibold)).padding(8).shadow(radius: 3)
                                }
                        }.buttonStyle(.plain).accessibilityLabel("Open post by \(post.username)")
                    }
                }
            }
        }
    }
    private func contentValue(_ post: StudioPost) -> String {
        switch sort {
        case "Views": return FeedNumber.compact(post.views ?? 0)
        case "Viewers": return FeedNumber.compact(post.insightViewers ?? 0)
        case "Follows": return FeedNumber.compact(post.insightFollows ?? 0)
        case "Likes": return FeedNumber.compact(post.likes)
        case "Comments": return FeedNumber.compact(post.comments)
        case "Reposts": return FeedNumber.compact(post.reposts)
        case "Shares": return FeedNumber.compact(post.shares)
        case "Saves": return FeedNumber.compact(post.saves)
        default: return PostDateLabel.text(date: post.publishedAt, style: post.dateStyle, custom: post.customDateLabel)
        }
    }
    private var audience: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("Followers").font(.system(size: 20, weight: .bold)); Spacer(); periodMenu }
            Text(report.followerCount.formatted()).font(.system(size: 32, weight: .bold)).padding(.top, 18)
            Text(DashboardStyle.percent(report.followerChangePercent)).font(.system(size: 12)).foregroundStyle(Palette.muted).padding(.top, 5)
            Text("Follower growth over time").font(.system(size: 16, weight: .bold)).padding(.top, 34)
            DashboardChips(values: ["Overall", "Follows", "Unfollows"], selection: $growth).padding(.top, 20)
            DashboardLineChart(values: chartValues(growth), start: rangeStart, end: report.endDate, signed: growth == "Overall")
                .frame(height: 174).padding(.horizontal, 12).padding(.top, 48)
            infoHeading("Gender").padding(.top, 44)
            DashboardBar(label: "Women", value: report.womenPercent, maximum: 100, valueLabel: DashboardStyle.percent(report.womenPercent)).padding(.top, 16)
            DashboardBar(label: "Men", value: 100 - report.womenPercent, maximum: 100, valueLabel: DashboardStyle.percent(100 - report.womenPercent), color: DashboardStyle.pink).padding(.top, 14)
            infoHeading("Age range").padding(.top, 42)
            legend(first: "Women", second: "Men").padding(.top, 22).padding(.bottom, 12)
            ForEach(report.ages) { segment in
                DashboardBar(label: segment.name, value: segment.percent, maximum: 100, valueLabel: DashboardStyle.percent(segment.percent), firstShare: segment.womenShare).padding(.bottom, 15)
            }
            infoHeading("Top locations").padding(.top, 28)
            DashboardChips(values: ["Countries", "Cities"], selection: $location).padding(.top, 16).padding(.bottom, 20)
            ForEach(location == "Countries" ? report.countries : report.cities) { segment in
                DashboardBar(label: segment.name, value: segment.percent, maximum: 100, valueLabel: DashboardStyle.percent(segment.percent)).padding(.bottom, 15)
            }
            infoHeading("Follower active times").padding(.top, 28)
            Text("Based on your current time zone (\(TimeZone.current.abbreviation() ?? TimeZone.current.identifier))").font(.system(size: 12)).foregroundStyle(Palette.muted).padding(.top, 6)
            HStack(spacing: 6) {
                ForEach(0..<7) { day in
                    Button { weekday = day } label: { Text(DashboardStyle.weekdays[day]).font(.system(size: 12, weight: .semibold)).frame(maxWidth: .infinity).padding(.vertical, 10).background(weekday == day ? Palette.surface : .clear, in: Capsule()).overlay(Capsule().stroke(Palette.surface)) }.buttonStyle(.plain)
                }
            }.padding(.top, 14)
            activeChart.padding(.top, 20)
            Text("When followers are most active").font(.system(size: 14, weight: .semibold)).padding(.top, 32)
            ForEach(mostActiveWeekdays, id: \.self) { day in
                VStack(alignment: .leading, spacing: 5) {
                    Text(DashboardStyle.fullWeekdays[day]).fontWeight(.semibold)
                    Text(bestHours(day))
                }.font(.system(size: 14)).padding(.top, 18)
            }
        }.padding(.horizontal, 16)
    }
    private var activeChart: some View {
        HStack(alignment: .bottom, spacing: 4) {
            let hours = report.activeDays.first { $0.id == weekday }?.hours ?? Array(repeating: 0, count: 8)
            ForEach(0..<8) { index in
                VStack(spacing: 12) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 8).fill(DashboardStyle.magenta).frame(height: max(1, hours[index] / 100 * 205))
                    Text(DashboardStyle.hourLabels[index]).font(.system(size: 12)).foregroundStyle(Palette.muted)
                }.frame(maxWidth: .infinity)
            }
        }.frame(height: 240)
    }
    private var mostActiveWeekdays: [Int] {
        report.activeDays.filter { $0.hours.contains(where: { $0 > 0 }) }.sorted { lhs, rhs in
            let left = lhs.hours.reduce(0, +), right = rhs.hours.reduce(0, +)
            return left == right ? lhs.id < rhs.id : left > right
        }.prefix(3).map(\.id)
    }
    private func bestHours(_ day: Int) -> String {
        let hours = report.activeDays.first { $0.id == day }?.hours ?? []
        guard let index = hours.indices.max(by: { hours[$0] < hours[$1] }), hours[index] > 0 else { return "No activity recorded" }
        return DashboardStyle.hourRanges[index]
    }
    private var rangeStart: Date { Calendar.current.date(byAdding: .day, value: -(period - 1), to: report.endDate) ?? report.endDate }
    private func chartValues(_ name: String) -> [Double] {
        let calendar = Calendar.current
        return (0..<period).map { index in
            let date = calendar.date(byAdding: .day, value: index - period + 1, to: report.endDate)!
            let day = report.days.first { calendar.isDate($0.date, inSameDayAs: date) }
            switch name {
            case "Views": return Double(day?.views ?? 0)
            case "Interactions": return Double(day?.interactions ?? 0)
            case "Follows": return Double(day?.follows ?? 0)
            case "Unfollows": return Double(day?.unfollows ?? 0)
            default: return Double((day?.follows ?? 0) - (day?.unfollows ?? 0))
            }
        }
    }
    private func infoHeading(_ title: String) -> some View {
        HStack(spacing: 7) { Text(title).font(.system(size: 16, weight: .bold)); Image(systemName: "info.circle").font(.system(size: 14)) }
    }
    private func legend(first: String = "Followers", second: String = "Non-followers") -> some View {
        HStack(spacing: 16) {
            HStack(spacing: 6) { Circle().fill(DashboardStyle.magenta).frame(width: 8, height: 8); Text(first) }
            HStack(spacing: 6) { Circle().fill(DashboardStyle.pink).frame(width: 8, height: 8); Text(second) }
        }.font(.system(size: 12)).foregroundStyle(Palette.muted)
    }
}

enum DashboardStyle {
    static let magenta = Color(red: 0.85, green: 0.16, blue: 0.83)
    static let pink = Color(red: 0.91, green: 0.47, blue: 0.88)
    static let blue = Color(red: 0.30, green: 0.34, blue: 1)
    static let weekdays = ["Su", "M", "Tu", "W", "Th", "F", "Sa"]
    static let fullWeekdays = ["Sundays", "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays"]
    static let hourLabels = ["12a", "3a", "6a", "9a", "12p", "3p", "6p", "9p"]
    static let hourRanges = ["12 AM – 3 AM", "3 AM – 6 AM", "6 AM – 9 AM", "9 AM – 12 PM", "12 PM – 3 PM", "3 PM – 6 PM", "6 PM – 9 PM", "9 PM – 12 AM"]
    static func percent(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) + "%" }
    static func dateRange(_ value: DashboardSettings) -> String {
        let start = Calendar.current.date(byAdding: .day, value: -(value.periodDays - 1), to: value.endDate) ?? value.endDate
        let format = Date.FormatStyle().month(.abbreviated).day().locale(Locale(identifier: "en_US"))
        return start.formatted(format) + " - " + value.endDate.formatted(format)
    }
}

private struct DashboardChips: View {
    let values: [String]
    @Binding var selection: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(values, id: \.self) { value in
                    Button { selection = value } label: {
                        Text(value).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 13).frame(height: 38)
                            .background(selection == value ? Palette.surface : .clear, in: Capsule()).overlay(Capsule().stroke(Palette.surface, lineWidth: 1))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}
private struct DashboardBar: View {
    let label: String
    let value: Double
    let maximum: Double
    let valueLabel: String
    var firstShare: Double? = nil
    var color = DashboardStyle.magenta
    private var fraction: Double { min(1, max(0, value / max(1, maximum))) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.system(size: 14))
            HStack(spacing: 14) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2).fill(Palette.surface)
                        HStack(spacing: 1) {
                            Rectangle().fill(color)
                            if let firstShare { Rectangle().fill(DashboardStyle.pink).frame(width: max(0, proxy.size.width * fraction * (1 - firstShare / 100))) }
                        }.frame(width: max(0, proxy.size.width * fraction)).clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                }.frame(height: 8)
                Text(valueLabel).font(.system(size: 14, weight: .semibold)).frame(minWidth: 24, alignment: .trailing)
            }
        }
    }
}
private struct DashboardLineChart: View {
    let values: [Double]
    let start: Date
    let end: Date
    var signed = false
    private var upper: Double { max(signed ? 2 : 10, (values.max() ?? 0) * 1.15) }
    private var lower: Double { signed ? min(-2, (values.min() ?? 0) * 1.15) : 0 }
    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { proxy in
                let w = max(1, proxy.size.width - 26), h = max(1, proxy.size.height - 5)
                ZStack(alignment: .topLeading) {
                    ForEach(0..<3) { i in
                        let number = upper - (upper - lower) * Double(i) / 2
                        Text((number < 0 ? "−" : "") + FeedNumber.compact(Int(abs(number)))).font(.system(size: 11)).foregroundStyle(Palette.muted)
                            .position(x: 5, y: CGFloat(i) / 2 * h)
                        Path { p in p.move(to: CGPoint(x: 26, y: CGFloat(i) / 2 * h)); p.addLine(to: CGPoint(x: proxy.size.width, y: CGFloat(i) / 2 * h)) }.stroke(Palette.surface, lineWidth: 1)
                    }
                    Path { path in
                        for (i, value) in values.enumerated() {
                            let point = CGPoint(x: 26 + CGFloat(i) / CGFloat(max(1, values.count - 1)) * w, y: CGFloat(1 - (value - lower) / (upper - lower)) * h)
                            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                        }
                    }.stroke(DashboardStyle.magenta, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
            }
            HStack {
                Text(start, format: .dateTime.month(.abbreviated).day()); Spacer()
                Text(start.addingTimeInterval(end.timeIntervalSince(start) / 2), format: .dateTime.month(.abbreviated).day()); Spacer()
                Text(end, format: .dateTime.month(.abbreviated).day())
            }.font(.system(size: 11)).foregroundStyle(Palette.muted).padding(.leading, 26)
        }.accessibilityElement(children: .ignore).accessibilityLabel("Trend chart").accessibilityValue("\(values.count) daily values, from \(values.first ?? 0) to \(values.last ?? 0)")
    }
}

private struct DashboardTool: Identifiable {
    var title: String
    var symbol: String
    var subtitle = ""
    var isNew = false
    var id: String { title }
    static let practices = Self(title: "Best practices", symbol: "graduationcap", isNew: true)
    static let monetization = Self(title: "Monetization tools", symbol: "banknote")
    static let items = [Self(title: "Monthly recap", symbol: "clock.arrow.circlepath", subtitle: "See what you made happen last month.", isNew: true), practices,
        Self(title: "Inspiration on Edits", symbol: "rectangle.split.2x1"), Self(title: "Ad tools", symbol: "arrow.up.right"),
        Self(title: "Competitive insights", symbol: "person.crop.circle.badge.checkmark", subtitle: "Try Meta One"), Self(title: "Trial reels", symbol: "play.rectangle.on.rectangle")]
}
private struct DashboardToolRow: View {
    let tool: DashboardTool
    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: tool.symbol).font(.system(size: 23)).frame(width: 23)
            VStack(alignment: .leading, spacing: 2) {
                Text(tool.title).font(.system(size: 16))
                if !tool.subtitle.isEmpty { Text(tool.subtitle).font(.system(size: 13)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 5)
            if tool.isNew { Text("New").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 15).padding(.vertical, 7).background(DashboardStyle.blue, in: Capsule()) }
            Image(systemName: "chevron.right").foregroundStyle(Palette.muted).font(.system(size: 14))
        }.frame(minHeight: 47).padding(.horizontal, 16).padding(.vertical, 5).contentShape(Rectangle())
    }
}
private struct DashboardToolsScreen: View {
    let username: String
    var body: some View {
        VStack(spacing: 0) {
            PreviewBackHeader(title: "Your tools") { Color.clear }
            ScrollView { ForEach(DashboardTool.items + [.monetization]) { tool in NavigationLink { DashboardToolScreen(tool: tool, username: username) } label: { DashboardToolRow(tool: tool) }.buttonStyle(.plain) } }
        }.background(Palette.background).toolbar(.hidden, for: .navigationBar).nativeSwipeBack()
    }
}
private struct DashboardToolScreen: View {
    let tool: DashboardTool
    let username: String
    var body: some View {
        VStack(spacing: 0) {
            PreviewBackHeader(title: tool.title) { Color.clear }
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Image(systemName: tool.symbol).font(.system(size: 34))
                    Text(tool.title).font(.title2.bold())
                    Text(tool.title == "Best practices" ? "Share consistently, choose clear covers, and use your insights to learn what your audience enjoys." : "Explore your content and audience trends in your dashboard. Publishing, advertising, and monetization services are not connected in this preview.").foregroundStyle(Palette.muted)
                    NavigationLink("View Insights") { InsightsScreen(username: username) }.fontWeight(.semibold).foregroundStyle(DashboardStyle.blue)
                    NavigationLink("Customize Statistics") { DashboardEditor(username: username) }.foregroundStyle(DashboardStyle.blue)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }
        }.background(Palette.background).toolbar(.hidden, for: .navigationBar).nativeSwipeBack()
    }
}


#Preview("Dashboard") {
    NavigationStack { DashboardScreen(username: "_.wp1") }
        .environmentObject(AccountStore()).environmentObject(PreviewRouter()).environmentObject(PreviewSocialStore())
        .preferredColorScheme(.dark).foregroundStyle(.white).environment(\.locale, Locale(identifier: "en_US"))
}
#Preview("Insights") {
    NavigationStack { InsightsScreen(username: "_.wp1") }
        .environmentObject(AccountStore()).environmentObject(PreviewRouter()).environmentObject(PreviewSocialStore())
        .preferredColorScheme(.dark).foregroundStyle(.white).environment(\.locale, Locale(identifier: "en_US"))
}
