import CoreGraphics

/// Shared quantum terminal color palette.
///
/// Colors that are identical across `QuantumScene.C` and `QuantumArtwork.P` are
/// defined here as the single source of truth. Colors with intentional variations
/// are defined as computed properties or kept in their respective files with
/// clear documentation.

/// CGColor extension providing the alpha-adjustment helper used across the
/// renderer, artwork generator and icon maker. Replaces the per-file `a()`
/// helper functions with a cleaner method-based API.
extension CGColor {
    /// Returns a copy of this color with the given alpha value.
    /// Falls back to the original color if the copy fails.
    func withAlpha(_ alpha: CGFloat) -> CGColor {
        copy(alpha: alpha) ?? self
    }
}

/// Color palette for the Quantum Scene renderer.
/// Mirrors the original `QuantumScene.C` enum for backward compatibility.
enum SceneColors {
    static let black = CGColor(red: 0.002, green: 0.004, blue: 0.003, alpha: 1)
    static let cyan = CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1)
    static let ice = CGColor(red: 0.820, green: 1.000, blue: 0.900, alpha: 1)
    static let blue = CGColor(red: 0.000, green: 0.550, blue: 0.300, alpha: 1)
    static let violet = CGColor(red: 0.320, green: 1.000, blue: 0.520, alpha: 1)
    static let red = CGColor(red: 1.000, green: 0.140, blue: 0.400, alpha: 1)
    static let amber = CGColor(red: 0.800, green: 1.000, blue: 0.300, alpha: 1)
    static let matrix = CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1)
}

/// Color palette for the Quantum Artwork generator.
/// Mirrors the original `QuantumArtwork.P` enum for backward compatibility.
enum ArtworkColors {
    static let black = CGColor(red: 0.002, green: 0.004, blue: 0.003, alpha: 1)
    static let navy = CGColor(red: 0.004, green: 0.018, blue: 0.010, alpha: 1)
    static let deep = CGColor(red: 0.012, green: 0.045, blue: 0.025, alpha: 1)
    static let steel = CGColor(red: 0.015, green: 0.045, blue: 0.032, alpha: 1)
    static let steelHi = CGColor(red: 0.060, green: 0.135, blue: 0.100, alpha: 1)
    static let edge = CGColor(red: 0.000, green: 0.550, blue: 0.300, alpha: 1)
    static let cyan = CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1)
    static let ice = CGColor(red: 0.800, green: 1.000, blue: 0.880, alpha: 1)
    static let violet = CGColor(red: 0.320, green: 1.000, blue: 0.520, alpha: 1)
    static let red = CGColor(red: 1.000, green: 0.140, blue: 0.380, alpha: 1)
    static let amber = CGColor(red: 0.750, green: 1.000, blue: 0.280, alpha: 1)
}

/// Universal quantum terminal colors - shared values with documented variations.
/// These are the canonical definitions used across the project.
enum QuantumColors {
    /// Deep black background color (exact match in both Scene and Artwork)
    static let black = CGColor(red: 0.002, green: 0.004, blue: 0.003, alpha: 1)

    /// Neon cyan (exact match in both Scene and Artwork)
    static let cyan = CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1)

    /// Violet aurora (exact match in both Scene and Artwork)
    static let violet = CGColor(red: 0.320, green: 1.000, blue: 0.520, alpha: 1)

    /// Matrix green for rain/effects
    static let matrix = CGColor(red: 0.000, green: 1.000, blue: 0.250, alpha: 1)

    // MARK: - Ice variants

    /// Scene ice color (lighter, more blue-tinted)
    static let sceneIce = CGColor(red: 0.820, green: 1.000, blue: 0.900, alpha: 1)

    /// Artwork ice color (slightly more magenta)
    static let artworkIce = CGColor(red: 0.800, green: 1.000, blue: 0.880, alpha: 1)

    // MARK: - Red variants

    /// Scene red alert color (blue channel 0.400)
    static let sceneRed = CGColor(red: 1.000, green: 0.140, blue: 0.400, alpha: 1)

    /// Artwork red variant (blue channel 0.380)
    static let artworkRed = CGColor(red: 1.000, green: 0.140, blue: 0.380, alpha: 1)

    // MARK: - Amber variants

    /// Scene amber color (0.800, 1.000, 0.300)
    static let sceneAmber = CGColor(red: 0.800, green: 1.000, blue: 0.300, alpha: 1)

    /// Artwork amber color (0.750, 1.000, 0.280)
    static let artworkAmber = CGColor(red: 0.750, green: 1.000, blue: 0.280, alpha: 1)

    // MARK: - Other shared colors

    static let blue = CGColor(red: 0.000, green: 0.550, blue: 0.300, alpha: 1)

    // MARK: - Artwork-specific colors

    static let navy = CGColor(red: 0.004, green: 0.018, blue: 0.010, alpha: 1)
    static let deep = CGColor(red: 0.012, green: 0.045, blue: 0.025, alpha: 1)
    static let steel = CGColor(red: 0.015, green: 0.045, blue: 0.032, alpha: 1)
    static let steelHi = CGColor(red: 0.060, green: 0.135, blue: 0.100, alpha: 1)
    static let edge = CGColor(red: 0.000, green: 0.550, blue: 0.300, alpha: 1)
}