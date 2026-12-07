import SwiftUI

/*
Muscle chart polygon geometry adapted from react-body-highlighter.
https://github.com/giavinh79/react-body-highlighter/tree/28035c2c11d49038026e5c7e038c623f331edb60
MIT License

Copyright (c) 2020 GV79

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

enum ProgressMuscleHeatTier: Int, Equatable, CaseIterable {
    case unworked = 0
    case low = 1
    case medium = 2
    case peak = 3

    /// Maps a muscle group's weekly completed work-set count into a luminance-true intensity tier.
    static func tier(for count: Int, maxCount: Int) -> Self {
        guard count > 0, maxCount > 0 else { return .unworked }
        let ratio = Double(count) / Double(maxCount)
        if ratio >= 0.85 { return .peak }
        if ratio >= 0.58 { return .medium }
        return .low
    }

    /// Electric Volt luminance ladder on the matte carbon `#111518` darkroom stage (peak = 14.3:1 contrast).
    var darkroomFill: Color {
        switch self {
        case .unworked: return AppTheme.carbonStageSubtle
        case .low: return AppTheme.accent.opacity(0.30)
        case .medium: return AppTheme.accent.opacity(0.58)
        case .peak: return AppTheme.accent
        }
    }

    var darkroomBarFill: Color {
        switch self {
        case .unworked: return Color.white.opacity(0.12)
        case .low: return AppTheme.accent.opacity(0.38)
        case .medium: return AppTheme.accent.opacity(0.64)
        case .peak: return AppTheme.accent
        }
    }
}

struct ProgressMuscleFigure: View {
    let countsByGroup: [String: Int]
    let select: (String) -> Void
    var figureHeight: CGFloat = 156

    private var maxCount: Int {
        countsByGroup.values.max() ?? 0
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            MuscleSilhouetteColumn(
                back: false,
                countsByGroup: countsByGroup,
                maxCount: maxCount,
                height: figureHeight,
                regions: Self.frontRegions,
                select: select
            )
            MuscleSilhouetteColumn(
                back: true,
                countsByGroup: countsByGroup,
                maxCount: maxCount,
                height: figureHeight,
                regions: Self.backRegions,
                select: select
            )
        }
    }

    private struct Region { let back: Bool; let group: String?; let coordinates: [Double] }
    private static let frontRegions: [Region] = regions.filter { !$0.back }
    private static let backRegions: [Region] = regions.filter(\.back)

    private struct MuscleSilhouetteColumn: View {
        let back: Bool
        let countsByGroup: [String: Int]
        let maxCount: Int
        let height: CGFloat
        let regions: [Region]
        let select: (String) -> Void

        var body: some View {
            VStack(spacing: 6) {
                GeometryReader { geometry in
                    ZStack {
                        ForEach(Array(regions.enumerated()), id: \.offset) { _, region in
                            let polygon = MusclePolygon(coordinates: region.coordinates, height: back ? 2200 : 2000)
                            if let group = region.group {
                                let count = countsByGroup[group, default: 0]
                                let tier = ProgressMuscleHeatTier.tier(for: count, maxCount: maxCount)
                                Button { select(group) } label: {
                                    polygon
                                        .fill(tier.darkroomFill)
                                        .overlay { polygon.stroke(AppTheme.ink, lineWidth: 0.9) }
                                }
                                .buttonStyle(.plain)
                                .contentShape(polygon)
                                .accessibilityLabel("\(back ? "背面" : "正面")\(group)，\(count) 组")
                            } else {
                                polygon
                                    .fill(AppTheme.carbonStageJoint)
                                    .overlay { polygon.stroke(AppTheme.ink, lineWidth: 0.5) }
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .frame(width: min(geometry.size.width, 78), height: geometry.size.height)
                    .frame(maxWidth: .infinity)
                }
                .frame(height: height)
                Text(back ? "背面" : "正面")
                    .font(AppTheme.Typography.caption)
                    .foregroundStyle(Color.white.opacity(0.62))
            }
            .frame(maxWidth: .infinity)
        }
    }
    private static let regions: [Region] = [
        Region(back: false, group: "胸部", coordinates: [518, 416, 510, 551, 580, 580, 678, 555, 706, 473, 620, 416]),
        Region(back: false, group: "胸部", coordinates: [298, 465, 314, 555, 408, 580, 482, 551, 478, 420, 376, 420]),
        Region(back: false, group: "核心", coordinates: [686, 633, 673, 571, 588, 596, 600, 641, 604, 833, 657, 788, 665, 698]),
        Region(back: false, group: "核心", coordinates: [339, 784, 331, 718, 310, 633, 322, 571, 408, 592, 392, 633, 392, 837]),
        Region(back: false, group: "核心", coordinates: [563, 592, 580, 641, 584, 780, 584, 927, 563, 984, 551, 1041, 514, 1078, 510, 845, 506, 673, 510, 571]),
        Region(back: false, group: "核心", coordinates: [437, 588, 486, 571, 490, 673, 486, 845, 482, 1073, 445, 1037, 408, 914, 408, 784, 412, 645]),
        Region(back: false, group: "手臂", coordinates: [167, 682, 180, 714, 229, 661, 290, 539, 278, 494, 204, 559]),
        Region(back: false, group: "手臂", coordinates: [714, 494, 702, 547, 763, 661, 816, 718, 829, 690, 788, 555]),
        Region(back: false, group: "手臂", coordinates: [694, 555, 694, 616, 759, 727, 776, 702, 755, 673]),
        Region(back: false, group: "手臂", coordinates: [224, 694, 298, 555, 298, 608, 229, 731]),
        Region(back: false, group: nil, coordinates: [555, 237, 506, 335, 506, 392, 616, 400, 706, 449, 694, 367, 633, 351, 584, 306]),
        Region(back: false, group: nil, coordinates: [290, 449, 302, 371, 363, 351, 412, 302, 445, 245, 490, 339, 486, 392, 380, 396]),
        Region(back: false, group: "肩部", coordinates: [784, 531, 796, 478, 792, 412, 759, 380, 710, 363, 722, 429, 714, 473]),
        Region(back: false, group: "肩部", coordinates: [282, 473, 212, 531, 200, 478, 204, 408, 245, 371, 286, 371, 269, 433]),
        Region(back: false, group: nil, coordinates: [424, 29, 400, 118, 420, 196, 461, 233, 498, 253, 547, 224, 576, 192, 592, 102, 571, 24, 498, 0]),
        Region(back: false, group: "腿部", coordinates: [527, 1102, 543, 1249, 600, 1102, 620, 1000, 649, 943, 600, 927, 567, 1045]),
        Region(back: false, group: "腿部", coordinates: [478, 1106, 449, 1253, 420, 1159, 404, 1131, 396, 1073, 380, 1024, 347, 939, 396, 922, 416, 992, 437, 1053]),
        Region(back: false, group: "腿部", coordinates: [347, 988, 371, 1082, 371, 1278, 343, 1371, 310, 1327, 294, 1200, 282, 1114, 294, 1008, 322, 947]),
        Region(back: false, group: "腿部", coordinates: [633, 1057, 645, 1000, 669, 947, 702, 1012, 710, 1118, 682, 1331, 653, 1376, 624, 1286, 620, 1114]),
        Region(back: false, group: "腿部", coordinates: [388, 1294, 384, 1122, 412, 1184, 445, 1294, 429, 1351, 400, 1461, 363, 1465, 355, 1400]),
        Region(back: false, group: "腿部", coordinates: [596, 1457, 555, 1290, 608, 1139, 612, 1302, 641, 1396, 629, 1465]),
        Region(back: false, group: "腿部", coordinates: [327, 1384, 265, 1457, 257, 1367, 257, 1273, 269, 1143, 294, 1335]),
        Region(back: false, group: "腿部", coordinates: [718, 1131, 739, 1241, 739, 1404, 727, 1457, 665, 1384, 702, 1335]),
        Region(back: false, group: nil, coordinates: [339, 1400, 347, 1433, 355, 1473, 363, 1510, 351, 1567, 298, 1567, 273, 1527, 273, 1473, 302, 1441]),
        Region(back: false, group: nil, coordinates: [657, 1400, 722, 1478, 722, 1522, 698, 1571, 649, 1567, 629, 1510]),
        Region(back: false, group: "小腿", coordinates: [714, 1604, 735, 1535, 767, 1612, 796, 1678, 784, 1878, 796, 1955, 747, 1955]),
        Region(back: false, group: "小腿", coordinates: [249, 1947, 278, 1649, 282, 1604, 261, 1543, 249, 1576, 224, 1616, 208, 1678, 220, 1882, 208, 1955]),
        Region(back: false, group: "小腿", coordinates: [727, 1951, 698, 1592, 653, 1584, 641, 1624, 641, 1653, 657, 1771]),
        Region(back: false, group: "小腿", coordinates: [355, 1584, 359, 1624, 359, 1669, 351, 1722, 351, 1767, 322, 1820, 306, 1873, 269, 1947, 273, 1878, 282, 1804, 286, 1755, 290, 1698, 298, 1641, 302, 1588]),
        Region(back: false, group: "手臂", coordinates: [61, 886, 102, 751, 147, 702, 163, 743, 192, 735, 45, 976, 0, 1000]),
        Region(back: false, group: "手臂", coordinates: [845, 698, 833, 735, 800, 731, 951, 984, 1000, 1004, 935, 894, 898, 763]),
        Region(back: false, group: "手臂", coordinates: [776, 722, 776, 776, 804, 841, 853, 898, 922, 1012, 947, 996]),
        Region(back: false, group: "手臂", coordinates: [69, 1012, 135, 906, 188, 841, 216, 771, 212, 718, 49, 988]),
        Region(back: true, group: nil, coordinates: [506, 0, 460, 9, 409, 55, 404, 128, 451, 200, 557, 200, 591, 136, 596, 47, 557, 13]),
        Region(back: true, group: "背部", coordinates: [447, 217, 477, 217, 472, 383, 477, 647, 383, 532, 353, 409, 311, 366, 391, 332, 438, 272]),
        Region(back: true, group: "背部", coordinates: [523, 217, 557, 217, 566, 272, 609, 328, 689, 366, 647, 404, 617, 532, 523, 647, 532, 383]),
        Region(back: true, group: "肩部", coordinates: [294, 370, 230, 391, 174, 443, 183, 536, 243, 494, 272, 464]),
        Region(back: true, group: "肩部", coordinates: [711, 370, 783, 396, 826, 447, 817, 536, 749, 489, 723, 451]),
        Region(back: true, group: "背部", coordinates: [311, 387, 281, 489, 285, 553, 340, 753, 472, 711, 472, 664, 366, 540, 336, 413]),
        Region(back: true, group: "背部", coordinates: [689, 387, 719, 494, 715, 562, 660, 753, 528, 711, 528, 664, 634, 545, 664, 417]),
        Region(back: true, group: "手臂", coordinates: [268, 498, 179, 557, 145, 723, 166, 817, 217, 638, 268, 557]),
        Region(back: true, group: "手臂", coordinates: [736, 502, 821, 557, 860, 732, 834, 821, 779, 630, 732, 557]),
        Region(back: true, group: "手臂", coordinates: [268, 583, 268, 685, 230, 753, 191, 774, 226, 655]),
        Region(back: true, group: "手臂", coordinates: [728, 583, 770, 647, 804, 774, 766, 753, 728, 689]),
        Region(back: true, group: "背部", coordinates: [477, 728, 345, 770, 353, 834, 494, 1021, 468, 830]),
        Region(back: true, group: "背部", coordinates: [523, 728, 655, 770, 647, 834, 506, 1021, 532, 838]),
        Region(back: true, group: "手臂", coordinates: [864, 757, 911, 834, 932, 940, 1000, 1064, 962, 1043, 881, 894, 843, 838]),
        Region(back: true, group: "手臂", coordinates: [136, 757, 89, 838, 68, 936, 0, 1064, 38, 1043, 123, 885, 157, 830]),
        Region(back: true, group: "手臂", coordinates: [813, 796, 774, 779, 791, 847, 911, 1038, 932, 1089, 945, 1047]),
        Region(back: true, group: "手臂", coordinates: [187, 796, 221, 779, 209, 843, 94, 1030, 68, 1085, 51, 1047]),
        Region(back: true, group: "臀部", coordinates: [447, 996, 302, 1085, 298, 1187, 315, 1260, 472, 1213, 494, 1149]),
        Region(back: true, group: "臀部", coordinates: [553, 991, 511, 1145, 523, 1209, 681, 1260, 698, 1191, 694, 1085]),
        Region(back: true, group: "腿部", coordinates: [481, 1230, 447, 1230, 413, 1255, 451, 1443, 485, 1357, 489, 1294]),
        Region(back: true, group: "腿部", coordinates: [519, 1226, 557, 1234, 591, 1260, 549, 1443, 519, 1362, 511, 1294]),
        Region(back: true, group: "腿部", coordinates: [289, 1221, 311, 1294, 366, 1260, 353, 1353, 345, 1502, 294, 1583, 289, 1468, 277, 1413, 272, 1315]),
        Region(back: true, group: "腿部", coordinates: [715, 1217, 694, 1289, 638, 1260, 655, 1366, 664, 1502, 711, 1583, 715, 1477, 728, 1421, 736, 1319]),
        Region(back: true, group: "腿部", coordinates: [387, 1255, 443, 1460, 404, 1668, 362, 1528, 370, 1353]),
        Region(back: true, group: "腿部", coordinates: [617, 1255, 634, 1362, 643, 1532, 600, 1668, 562, 1464]),
        Region(back: true, group: nil, coordinates: [345, 1532, 311, 1591, 336, 1664, 374, 1626]),
        Region(back: true, group: nil, coordinates: [664, 1536, 630, 1630, 668, 1664, 694, 1591]),
        Region(back: true, group: "小腿", coordinates: [294, 1604, 285, 1672, 247, 1796, 238, 1928, 255, 1970, 285, 1932, 298, 1800, 319, 1711, 319, 1668]),
        Region(back: true, group: "小腿", coordinates: [374, 1651, 353, 1677, 332, 1719, 311, 1804, 302, 1919, 340, 2000, 387, 1906, 391, 1689]),
        Region(back: true, group: "小腿", coordinates: [630, 1651, 613, 1685, 617, 1906, 664, 1996, 706, 1919, 689, 1796, 668, 1702]),
        Region(back: true, group: "小腿", coordinates: [706, 1604, 723, 1685, 757, 1791, 766, 1928, 745, 1966, 723, 1936, 706, 1796, 681, 1681]),
        Region(back: true, group: "小腿", coordinates: [285, 1957, 302, 1957, 336, 2017, 306, 2200, 285, 2136, 268, 1983]),
        Region(back: true, group: "小腿", coordinates: [698, 1957, 719, 1957, 736, 1983, 719, 2132, 702, 2196, 672, 2021]),
    ]
}

private struct MusclePolygon: Shape {
    let coordinates: [Double]
    let height: Double
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for index in stride(from: 0, to: coordinates.count - 1, by: 2) {
            let point = CGPoint(x: coordinates[index] / 1000 * rect.width,
                                y: coordinates[index + 1] / height * rect.height)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}
