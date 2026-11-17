import SwiftUI

struct PlaceDetailView: View {
    let place: Place
    @EnvironmentObject private var environment: AppEnvironment
    @ScaledMetric(relativeTo: .body) private var evidenceIconWidth: CGFloat = 24

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldGuide.Spacing.lg) {
                VStack(alignment: .leading, spacing: FieldGuide.Spacing.xs) {
                    Text(place.name).font(FieldGuide.Typography.placeTitle)
                        .accessibilityAddTraits(.isHeader)
                    Text(place.category.rawValue.capitalized)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(FieldGuide.Palette.secondary)
                }
                if environment.isSynthetic {
                    Label("SYNTHETIC — NOT A VERIFIED PLACE", systemImage: "flask")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(FieldGuide.Palette.warning)
                        .padding(.horizontal, FieldGuide.Spacing.sm)
                        .padding(.vertical, FieldGuide.Spacing.xs)
                        .background(FieldGuide.Palette.surface, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(FieldGuide.Palette.warning, lineWidth: 1))
                }
                if let provenance = place.provenance {
                    if provenance.reviewStatus == .unreviewedCandidate {
                        Label("Unreviewed candidate — not checked by Third Spaces", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(FieldGuide.Palette.warning)
                    }
                    if let address = provenance.address {
                        Label(address, systemImage: "mappin.and.ellipse")
                    }
                } else {
                    Text("Original language: \(place.originalLanguage) · \(place.regionID)")
                        .font(.subheadline).foregroundStyle(FieldGuide.Palette.secondary)
                }
                VStack(alignment: .leading, spacing: FieldGuide.Spacing.sm) {
                    Text("Practical evidence").font(FieldGuide.Typography.section).accessibilityAddTraits(.isHeader)
                    VStack(alignment: .leading, spacing: 0) {
                        evidenceRow(icon: "clock", isKnown: false) {
                            Text("Hours unknown — check before visiting")
                        }
                        ForEach([FactKey.cost, .noise, .wifi, .outlets, .stepFreeEntrance, .accessibleToilet], id: \.self) { key in
                            Rectangle().fill(FieldGuide.Palette.divider).frame(height: 1).accessibilityHidden(true)
                            if let fact = place.facts.first(where: { $0.key == key }) {
                                evidenceRow(icon: key.icon, isKnown: fact.value != .unknown) {
                                    Text("\(key.label): \(fact.value.displayName)")
                                    Text("\(fact.source.attribution) · observed \(fact.source.observedAt.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.footnote).foregroundStyle(FieldGuide.Palette.secondary)
                                }
                            } else {
                                evidenceRow(icon: key.icon, isKnown: false) {
                                    Text("\(key.label): unknown — no source supplied")
                                }
                            }
                        }
                    }
                    .fieldGuideCard()
                }
                if let provenance = place.provenance {
                    sourceSection(provenance)
                }
                if let community = environment.community {
                    PlaceCommunitySection(place: place, community: community)
                }
                Text("Photos").font(FieldGuide.Typography.section).accessibilityAddTraits(.isHeader)
                if place.media.isEmpty {
                    Label("No approved photos yet", systemImage: "photo")
                        .foregroundStyle(FieldGuide.Palette.secondary)
                } else {
                    ForEach(place.media) { asset in
                        VStack(alignment: .leading, spacing: FieldGuide.Spacing.xs) {
                            Color.clear
                                .aspectRatio(4 / 3, contentMode: .fit)
                                .overlay { PlaceImage(asset: asset) }
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                            // Credit sits on the opaque page, never over the image.
                            Text(asset.creatorCredit)
                                .font(.footnote).foregroundStyle(FieldGuide.Palette.secondary)
                        }
                    }
                }
                Button {
                    Task { await environment.toggleSaved(place) }
                } label: {
                    Label(environment.isSaved(place) ? "Remove local save" : "Save on this device", systemImage: "bookmark")
                }
                .buttonStyle(FieldGuideActionStyle())
                Text("M2 detail preview. Community, directions and live contributions are not connected. No rating, opening-time or accessibility verification is implied.")
                    .font(.footnote).foregroundStyle(FieldGuide.Palette.secondary)
            }
            .padding(FieldGuide.Spacing.base)
            .frame(maxWidth: 720, alignment: .leading).frame(maxWidth: .infinity)
        }
        .foregroundStyle(FieldGuide.Palette.primary)
        .background(FieldGuide.Palette.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: place.shareText(areaName: place.provenance?.address ?? environment.areaName(for: place.regionID))) {
                    Label("Share this place", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("share-place")
            }
        }
    }

    /// One practical observation: leading symbol, the statement, then its dated source.
    /// Unknown values use the question mark and secondary ink so they never read as a negative.
    private func evidenceRow<Content: View>(icon: String, isKnown: Bool, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: FieldGuide.Spacing.sm) {
            Image(systemName: isKnown ? icon : "questionmark.circle")
                .foregroundStyle(isKnown ? FieldGuide.Palette.action : FieldGuide.Palette.secondary)
                .frame(width: evidenceIconWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: FieldGuide.Spacing.xxs) { content() }
                .foregroundStyle(isKnown ? FieldGuide.Palette.primary : FieldGuide.Palette.secondary)
        }
        .padding(FieldGuide.Spacing.base)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Record-level provenance: required for imported places and shown before any archive content.
    private func sourceSection(_ provenance: PlaceProvenance) -> some View {
        VStack(alignment: .leading, spacing: FieldGuide.Spacing.xs) {
            Text("Source").font(FieldGuide.Typography.section).foregroundStyle(FieldGuide.Palette.primary).accessibilityAddTraits(.isHeader)
            Text("\(provenance.sourceTitle) — \(provenance.publisher)")
            Text("Licence: \(provenance.license)")
            Text("Record \(provenance.sourceRecordID) · retrieved \(provenance.retrieved)")
            Text("Position: \(provenance.coordinateMethod)\(place.precision == .approximatePublic ? " · approximate" : "")")
            Text(provenance.citation)
            if let url = URL(string: provenance.sourceURL) {
                Link("View source dataset", destination: url).frame(minHeight: 44)
            }
        }
        .font(.footnote)
        .foregroundStyle(FieldGuide.Palette.secondary)
    }
}
