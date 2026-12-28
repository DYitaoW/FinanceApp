import SwiftUI

/// Standardized top header shared by all 4 root tabs (`Home`, `Insights`, `Transactions`, `Settings`)
/// so title font, size, baseline, padding, and trailing circular buttons align identically everywhere.
struct TabHeaderView<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    init(_ title: String, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(title)
                .font(.appScreenTitle)
                .foregroundStyle(AppColor.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                trailing()
            }
        }
        .frame(height: 44)
        .padding(.horizontal, AppMetrics.screenMargin)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(AppColor.canvas)
    }
}

extension TabHeaderView where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title) { EmptyView() }
    }
}

/// Consistent `42×42pt` circular icon surface used inside `TabHeaderView` across all tabs.
struct TabHeaderIcon: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.body.weight(.medium))
            .foregroundStyle(AppColor.inkPrimary)
            .frame(width: 42, height: 42)
            .background(AppColor.surface, in: Circle())
            .overlay(
                Circle()
                    .stroke(AppColor.hairline, lineWidth: AppMetrics.hairlineWidth)
            )
    }
}

/// Reusable Settings button pushed cleanly inside any root tab's `NavigationStack`.
struct TabHeaderSettingsButton: View {
    var body: some View {
        NavigationLink {
            SettingsView()
        } label: {
            TabHeaderIcon(systemName: "gearshape")
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
    }
}

#Preview("Light") {
    VStack(spacing: 0) {
        TabHeaderView("Home") {
            TabHeaderIcon(systemName: "clock.arrow.circlepath")
            TabHeaderIcon(systemName: "slider.horizontal.3")
            TabHeaderIcon(systemName: "plus")
        }
        TabHeaderView("Insights")
        TabHeaderView("Transactions") {
            TabHeaderIcon(systemName: "clock.arrow.circlepath")
        }
        TabHeaderView("Settings")
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(AppColor.canvas)
    .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    TabHeaderView("Home") {
        TabHeaderIcon(systemName: "clock.arrow.circlepath")
        TabHeaderIcon(systemName: "plus")
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(AppColor.canvas)
    .preferredColorScheme(.dark)
}
