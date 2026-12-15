import SwiftUI
import UIKit

struct BookCardView: View {
    let book: Book
    @Environment(\.colorScheme) private var colorScheme
    @State private var coverImage: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                coverContent
                    .aspectRatio(2.0 / 3.0, contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(DaBookPalette.shelfDivider(colorScheme), lineWidth: 0.75)
                    )
                    .shadow(
                        color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.10),
                        radius: 8,
                        x: 0,
                        y: 4
                    )

                // Format badge (top-right subtle pill)
                VStack {
                    HStack {
                        Spacer()
                        Text(book.format.displayName)
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .tracking(0.4)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.55), in: Capsule())
                            .padding(8)
                    }
                    Spacer()
                }

                // Minimalist progress indicator at bottom of cover
                if book.progress > 0 {
                    GeometryReader { geo in
                        VStack {
                            Spacer()
                            ZStack(alignment: .leading) {
                                Rectangle()
                                    .fill(Color.black.opacity(0.28))
                                    .frame(height: 3.5)
                                Rectangle()
                                    .fill(Color.white.opacity(0.92))
                                    .frame(width: geo.size.width * min(max(book.progress, 0), 1), height: 3.5)
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(DaBookPalette.primaryText(colorScheme))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 4) {
                    if !book.author.isEmpty {
                        Text(book.author)
                            .lineLimit(1)
                    } else if let firstCat = book.categories.first {
                        Text(firstCat.name)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if book.progress > 0 {
                        Text("\(book.progressPercentage)%")
                            .monospacedDigit()
                    }
                }
                .font(.system(size: 11.5))
                .foregroundStyle(DaBookPalette.secondaryText(colorScheme))
            }
            .padding(.horizontal, 2)
        }
        .task(id: book.coverPath) {
            loadCoverIfNeeded()
        }
    }

    @ViewBuilder
    private var coverContent: some View {
        if let coverImage {
            Image(uiImage: coverImage)
                .resizable()
                .scaledToFill()
        } else {
            placeholderCover
        }
    }

    private var placeholderCover: some View {
        let hue = Double(abs(book.title.hashValue) % 360) / 360.0
        let baseColor = Color(
            hue: hue,
            saturation: colorScheme == .dark ? 0.25 : 0.18,
            brightness: colorScheme == .dark ? 0.22 : 0.90
        )
        return ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [baseColor, baseColor.opacity(0.75)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(alignment: .leading, spacing: 6) {
                Spacer()
                Text(book.title)
                    .font(.system(size: 15, weight: .semibold, design: .serif))
                    .foregroundStyle(DaBookPalette.primaryText(colorScheme))
                    .lineLimit(4)
                if !book.author.isEmpty {
                    Text(book.author)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(DaBookPalette.secondaryText(colorScheme))
                        .lineLimit(2)
                }
            }
            .padding(12)
        }
    }

    private func loadCoverIfNeeded() {
        guard coverImage == nil,
              let url = LibraryImportService.shared.coverURL(for: book) else {
            return
        }
        if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
            self.coverImage = img
        }
    }
}
