extension AppColorTheme {
    func auroraPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0x9AECCC : 0x78DFBA,
                screenBackground: increased ? 0x070F14 : 0x101C20,
                cardBackground: increased ? 0x17282B : 0x21373A,
                cardBorder: increased ? 0x81B9AC : 0x3B615D,
                headerStart: increased ? 0x1A4046 : 0x26595D,
                headerEnd: increased ? 0x241B46 : 0x322956,
                decoration: increased ? 0x81D8BC : 0x64BBAC,
                activityPeak: increased ? 0x9AECCC : 0x78DFBA,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x005743 : 0x08745D,
            screenBackground: increased ? 0xF2FAF7 : 0xE9F7F2,
            cardBackground: 0xF8FFFC,
            cardBorder: increased ? 0x476F63 : 0xBDDCD0,
            headerStart: increased ? 0x154646 : 0x235E61,
            headerEnd: increased ? 0x241F4C : 0x302A60,
            decoration: increased ? 0x59BC89 : 0x8ADDAC,
            activityPeak: increased ? 0x005743 : 0x08745D,
            increasedContrast: increased
        )
    }

    func marigoldPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0xFFDA8F : 0xF8C66A,
                screenBackground: increased ? 0x140F08 : 0x22190D,
                cardBackground: increased ? 0x302315 : 0x3D3020,
                cardBorder: increased ? 0xBEA477 : 0x685439,
                headerStart: increased ? 0x4F3818 : 0x6C4B23,
                headerEnd: increased ? 0x322011 : 0x432B1B,
                decoration: increased ? 0xE9B862 : 0xBA8F47,
                activityPeak: increased ? 0xFFDA8F : 0xF8C66A,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x673C00 : 0x825100,
            screenBackground: increased ? 0xFFF9E9 : 0xFFF2D3,
            cardBackground: 0xFFFCF4,
            cardBorder: increased ? 0x806642 : 0xE6D0A0,
            headerStart: increased ? 0x5A3A11 : 0x795218,
            headerEnd: increased ? 0x3B270F : 0x533519,
            decoration: increased ? 0xDC9D29 : 0xF6C554,
            activityPeak: increased ? 0x673C00 : 0x825100,
            increasedContrast: increased
        )
    }

    func deepSeaPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0x9DE9F7 : 0x76D5E9,
                screenBackground: increased ? 0x051017 : 0x0A1923,
                cardBackground: increased ? 0x152934 : 0x1C3341,
                cardBorder: increased ? 0x87B4C7 : 0x37586D,
                headerStart: increased ? 0x153D4D : 0x22566C,
                headerEnd: increased ? 0x0C1F39 : 0x142D4F,
                decoration: increased ? 0x80CBDC : 0x569AB6,
                activityPeak: increased ? 0x9DE9F7 : 0x76D5E9,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x005161 : 0x006C80,
            screenBackground: increased ? 0xF0FAFC : 0xE5F4F8,
            cardBackground: 0xF7FDFF,
            cardBorder: increased ? 0x4A707F : 0xBEDAE1,
            headerStart: increased ? 0x124353 : 0x175B72,
            headerEnd: increased ? 0x0F243D : 0x15324D,
            decoration: increased ? 0x48B3CD : 0x70D3E0,
            activityPeak: increased ? 0x005161 : 0x006C80,
            increasedContrast: increased
        )
    }

    func emberPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0xFFC4AC : 0xFFAA8F,
                screenBackground: increased ? 0x170D0E : 0x241717,
                cardBackground: increased ? 0x322123 : 0x422A2B,
                cardBorder: increased ? 0xC99B90 : 0x754C43,
                headerStart: increased ? 0x5A2928 : 0x783A35,
                headerEnd: increased ? 0x381B2F : 0x4E293E,
                decoration: increased ? 0xEE9D85 : 0xC17963,
                activityPeak: increased ? 0xFFC4AC : 0xFFAA8F,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x812719 : 0xA43624,
            screenBackground: increased ? 0xFFF8F3 : 0xFFF0E7,
            cardBackground: 0xFFFBF8,
            cardBorder: increased ? 0x8B5549 : 0xEACABD,
            headerStart: increased ? 0x672922 : 0x873A32,
            headerEnd: increased ? 0x3D1C2C : 0x502838,
            decoration: increased ? 0xDC775C : 0xF8A586,
            activityPeak: increased ? 0x812719 : 0xA43624,
            increasedContrast: increased
        )
    }

    func blueHourPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0xB9CCFF : 0xA0BBFF,
                screenBackground: increased ? 0x090F1F : 0x10182A,
                cardBackground: increased ? 0x1B2940 : 0x26334A,
                cardBorder: increased ? 0x9BB0DB : 0x4A6086,
                headerStart: increased ? 0x24386C : 0x334F8D,
                headerEnd: increased ? 0x23193D : 0x312650,
                decoration: increased ? 0x9BB4F5 : 0x7E9CE4,
                activityPeak: increased ? 0xB9CCFF : 0xA0BBFF,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x193982 : 0x294CA6,
            screenBackground: increased ? 0xF4F7FF : 0xEAF0FF,
            cardBackground: 0xF9FBFF,
            cardBorder: increased ? 0x546A9C : 0xC8D5F0,
            headerStart: increased ? 0x253D7E : 0x2E50A1,
            headerEnd: increased ? 0x231A43 : 0x302553,
            decoration: increased ? 0x7C9CE4 : 0x98B6FF,
            activityPeak: increased ? 0x193982 : 0x294CA6,
            increasedContrast: increased
        )
    }

    func parchmentPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0xF0CCA6 : 0xDDBB97,
                screenBackground: increased ? 0x140E0C : 0x201A17,
                cardBackground: increased ? 0x31261F : 0x3B3029,
                cardBorder: increased ? 0xBAA38D : 0x665447,
                headerStart: increased ? 0x4B392E : 0x68503F,
                headerEnd: increased ? 0x312521 : 0x413532,
                decoration: increased ? 0xCCA987 : 0xAB8A6E,
                activityPeak: increased ? 0xF0CCA6 : 0xDDBB97,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x523C2D : 0x69503E,
            screenBackground: increased ? 0xFBF6EA : 0xF4EBDB,
            cardBackground: 0xFFFBF1,
            cardBorder: increased ? 0x746252 : 0xDBCEB9,
            headerStart: increased ? 0x4F3A2D : 0x6B5141,
            headerEnd: increased ? 0x332822 : 0x493B35,
            decoration: increased ? 0xAD8866 : 0xD0AD87,
            activityPeak: increased ? 0x523C2D : 0x69503E,
            increasedContrast: increased
        )
    }

    func wisteriaPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0xE0C9FF : 0xCFB3F7,
                screenBackground: increased ? 0x100B19 : 0x1B1527,
                cardBackground: increased ? 0x2B203A : 0x362A47,
                cardBorder: increased ? 0xB3A0CC : 0x64537B,
                headerStart: increased ? 0x493561 : 0x634B83,
                headerEnd: increased ? 0x2D2041 : 0x3C2B59,
                decoration: increased ? 0xC0A3E1 : 0x9A7DBD,
                activityPeak: increased ? 0xE0C9FF : 0xCFB3F7,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x542D7F : 0x6A4199,
            screenBackground: increased ? 0xFAF5FF : 0xF1EBFC,
            cardBackground: 0xFDF9FF,
            cardBorder: increased ? 0x70598A : 0xD7C9E8,
            headerStart: increased ? 0x493267 : 0x62478C,
            headerEnd: increased ? 0x2F204B : 0x41305F,
            decoration: increased ? 0xA581D1 : 0xC4ACED,
            activityPeak: increased ? 0x542D7F : 0x6A4199,
            increasedContrast: increased
        )
    }

    func neonDuskPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0xFFC2F6 : 0xFFA9F0,
                screenBackground: increased ? 0x100818 : 0x1F1026,
                cardBackground: increased ? 0x2D1A36 : 0x3B2547,
                cardBorder: increased ? 0xC398BD : 0x744976,
                headerStart: increased ? 0x582360 : 0x713679,
                headerEnd: increased ? 0x211B45 : 0x312759,
                decoration: increased ? 0xF194DF : 0xCE77C1,
                activityPeak: increased ? 0xFFC2F6 : 0xFFA9F0,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x76165C : 0x9B267C,
            screenBackground: increased ? 0xFDF4FA : 0xF9EAF5,
            cardBackground: 0xFFF9FE,
            cardBorder: increased ? 0x89527D : 0xE7C6DE,
            headerStart: increased ? 0x521F64 : 0x693080,
            headerEnd: increased ? 0x202040 : 0x272653,
            decoration: increased ? 0xCF63BA : 0xF387DB,
            activityPeak: increased ? 0x76165C : 0x9B267C,
            increasedContrast: increased
        )
    }
}
