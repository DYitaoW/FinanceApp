import SwiftUI

/// Popup grid sheet displaying curated SF Symbols for custom spending categories.
struct IconPickerSheet: View {
    struct IconOption: Identifiable, Hashable {
        let symbol: String
        let label: String
        var id: String { symbol }
    }

    static let allIcons: [IconOption] = [
        IconOption(symbol: "tag", label: "Tag"),
        IconOption(symbol: "pawprint", label: "Pets"),
        IconOption(symbol: "house", label: "Home"),
        IconOption(symbol: "building.2", label: "Rent"),
        IconOption(symbol: "sofa", label: "Furniture"),
        IconOption(symbol: "bed.double", label: "Hotel"),
        IconOption(symbol: "car", label: "Car"),
        IconOption(symbol: "fuelpump", label: "Gas"),
        IconOption(symbol: "tram", label: "Transit"),
        IconOption(symbol: "airplane", label: "Travel"),
        IconOption(symbol: "bicycle", label: "Bike"),
        IconOption(symbol: "figure.walk", label: "Walk"),
        IconOption(symbol: "cart", label: "Groceries"),
        IconOption(symbol: "bag", label: "Shopping"),
        IconOption(symbol: "tshirt", label: "Clothing"),
        IconOption(symbol: "gift", label: "Gifts"),
        IconOption(symbol: "fork.knife", label: "Dining"),
        IconOption(symbol: "cup.and.saucer", label: "Coffee"),
        IconOption(symbol: "takeoutbag.and.cup.and.straw", label: "Takeout"),
        IconOption(symbol: "wineglass", label: "Drinks"),
        IconOption(symbol: "gamecontroller", label: "Gaming"),
        IconOption(symbol: "film", label: "Movies"),
        IconOption(symbol: "tv", label: "TV"),
        IconOption(symbol: "music.note", label: "Music"),
        IconOption(symbol: "headphones", label: "Audio"),
        IconOption(symbol: "ticket", label: "Events"),
        IconOption(symbol: "book", label: "Books"),
        IconOption(symbol: "graduationcap", label: "School"),
        IconOption(symbol: "briefcase", label: "Work"),
        IconOption(symbol: "iphone", label: "Phone"),
        IconOption(symbol: "laptopcomputer", label: "Tech"),
        IconOption(symbol: "wifi", label: "Internet"),
        IconOption(symbol: "bolt", label: "Electric"),
        IconOption(symbol: "drop", label: "Water"),
        IconOption(symbol: "flame", label: "Heating"),
        IconOption(symbol: "wrench.and.screwdriver", label: "Tools"),
        IconOption(symbol: "hammer", label: "Repairs"),
        IconOption(symbol: "leaf", label: "Garden"),
        IconOption(symbol: "heart", label: "Health"),
        IconOption(symbol: "cross.case", label: "Medical"),
        IconOption(symbol: "pills", label: "Pharmacy"),
        IconOption(symbol: "dumbbell", label: "Fitness"),
        IconOption(symbol: "sparkles", label: "Care"),
        IconOption(symbol: "scissors", label: "Haircut"),
        IconOption(symbol: "camera", label: "Photo"),
        IconOption(symbol: "paintbrush", label: "Art"),
        IconOption(symbol: "figure.and.child.holdinghands", label: "Family"),
        IconOption(symbol: "creditcard", label: "Card"),
        IconOption(symbol: "banknote", label: "Cash"),
        IconOption(symbol: "star", label: "Other")
    ]

    static func option(for symbol: String) -> IconOption {
        allIcons.first { $0.symbol == symbol } ?? IconOption(symbol: symbol, label: "Icon")
    }

    @Environment(\.dismiss) private var dismiss
    @Binding var selectedSymbol: String

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Choose Icon")
                    .font(.appScreenTitle)
                    .foregroundStyle(AppColor.inkPrimary)

                Spacer()

                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(AppColor.inkSecondary)
                        .frame(width: 32, height: 32)
                        .background(AppColor.inset, in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppMetrics.screenMargin)
            .padding(.top, 20)

            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Self.allIcons) { option in
                        let isSelected = selectedSymbol == option.symbol
                        Button {
                            selectedSymbol = option.symbol
                            dismiss()
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: option.symbol)
                                    .font(.title3)
                                    .foregroundStyle(isSelected ? AppColor.sage : AppColor.inkPrimary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 50)
                                    .background(
                                        isSelected ? AppColor.sageTint : AppColor.surface,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(isSelected ? AppColor.sage : AppColor.hairline, lineWidth: isSelected ? 1.5 : AppMetrics.hairlineWidth)
                                    )

                                Text(option.label)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(isSelected ? AppColor.sage : AppColor.inkTertiary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, AppMetrics.screenMargin)
                .padding(.bottom, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppColor.canvas)
        .presentationBackground(AppColor.canvas)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

#Preview("Light") {
    @Previewable @State var symbol = "pawprint"
    return IconPickerSheet(selectedSymbol: $symbol)
        .preferredColorScheme(.light)
}

#Preview("Warm Dark") {
    @Previewable @State var symbol = "pawprint"
    return IconPickerSheet(selectedSymbol: $symbol)
        .preferredColorScheme(.dark)
}
