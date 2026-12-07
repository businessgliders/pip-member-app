import Foundation

/// One row from `get_merch_products`: studio merch, picked up at the studio.
nonisolated struct MerchProduct: Decodable, Identifiable, Equatable, Sendable {
    let merchId: String
    let slug: String
    let name: String
    let category: String?
    let tagline: String?
    let description: String?
    let priceCents: Int
    let currency: String?
    let optionLabel: String?
    let options: [String]?
    let details: [Detail]?
    let fabric: String?
    let care: String?
    let pickupNote: String?
    let imagePath: String?
    let fallbackAsset: String?
    let pairWithSlug: String?
    let isPreorder: Bool?
    let canPurchase: Bool?

    nonisolated struct Detail: Decodable, Equatable, Sendable {
        let label: String
        let value: String
    }

    var id: String { merchId }
    var priceText: String { ShopProduct.money(priceCents) }
    var purchasable: Bool { canPurchase ?? false }
    var choices: [String] { options ?? [] }

    static let storageBase = "https://ouckdjvsxozksskinkzf.supabase.co/storage/v1/object/public/merch/"

    /// Photo in the public `merch` bucket, once the studio uploads one.
    var imageURL: URL? {
        guard let path = imagePath?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else { return nil }
        let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        return URL(string: Self.storageBase + encoded)
    }

    var photoName: String { fallbackAsset ?? "studio_brampton" }
}
