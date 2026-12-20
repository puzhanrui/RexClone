import SwiftUI

// MARK: - Ratings & media

struct MediaRating: Identifiable, Hashable {
    let id = UUID()
    let source: String
    let value: String
}

struct CastCredit: Identifiable, Hashable {
    let id: String
    let name: String
    let role: String
    let art: String?
}

struct MediaEpisode: Identifiable, Hashable {
    let id: String
    let number: Int
    let title: String
    let overview: String
    let dateLine: String
    let durationMinutes: Int
    let art: String
    let hasResource: Bool
}

struct MediaSeason: Identifiable, Hashable {
    let id: String
    let name: String
    let episodes: [MediaEpisode]
    let hasResource: Bool
}

struct RelatedTitle: Identifiable, Hashable {
    let id: String
    let title: String
    let dateLine: String
    let overview: String
    let art: String
    let progressText: String?
    let progress: Double?
}

struct MediaItem: Identifiable {
    let id: String
    let title: String
    let originalTitle: String
    let year: Int
    let dateLine: String
    let genres: [String]
    let overview: String
    let art: String
    let poster: String
    let ratings: [MediaRating]
    let episodeCount: Int
    let runtimeMinutes: Int
    let progress: Double?
    let progressText: String?
    let cast: [String]
    let director: String
    let region: String

    var seasons: [MediaSeason] = []
    var credits: [CastCredit] = []
    var related: [RelatedTitle] = []
    var providerName: String = "腾讯视频"

    var isSeries: Bool { episodeCount > 1 }

    var chineseDateText: String {
        let parts = dateLine.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else {
            return dateLine
        }
        return "\(y)年\(m)月\(d)日"
    }

    var runtimeLabel: String {
        let h = runtimeMinutes / 60
        let m = runtimeMinutes % 60
        if h > 0 {
            return m > 0 ? "\(h)小时\(m)分钟" : "\(h)小时"
        }
        return "\(m)分钟"
    }

    var detailMetaLine: String {
        let tail: String
        if isSeries {
            tail = episodeCount > 0 ? "\(episodeCount)集" : ""
        } else {
            tail = runtimeMinutes > 0 ? runtimeLabel : ""
        }
        return [chineseDateText, region, tail].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var genreLine: String {
        genres.prefix(2).joined(separator: " ")
    }

    var metaLine: String {
        "\(genreLine) · \(dateLine)"
    }

    var durationText: String {
        "\(runtimeMinutes) 分钟"
    }
}

// MARK: - Library module

struct LibraryModule: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let version: String
    let badgeCount: Int
    let symbol: String
    let tintHex: UInt32
    let detail: String
}

// MARK: - Watch history entry

struct WatchItem: Identifiable {
    let id: String
    let item: MediaItem
    let progress: Double
    let progressText: String
    let episodeText: String
}

// MARK: - Catalog mock data

enum RexCatalog {
    static let heroItems: [MediaItem] = [
        MediaItem(
            id: "avengers5",
            title: "复仇者联盟5",
            originalTitle: "Avengers: Doomsday",
            year: 2026,
            dateLine: "2026-12-16",
            genres: ["科幻", "动作"],
            overview: "「复仇者联盟5」来自三个截然不同宇宙的传奇英雄们，将被推向一场生死对决，并最终直面一股前所未见、足以撼动整个多元宇宙的力量。",
            art: "art-01.jpg",
            poster: "poster-dune.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "7.2"),
                MediaRating(source: "豆瓣", value: "7.5"),
                MediaRating(source: "IMDb", value: "7.9")
            ],
            episodeCount: 1,
            runtimeMinutes: 148,
            progress: nil,
            progressText: nil,
            cast: ["小罗伯特·唐尼", "克里斯·埃文斯", "佩德罗·帕斯卡"],
            director: "罗素兄弟",
            region: "美国"
        ),
        MediaItem(
            id: "dune2",
            title: "沙丘2",
            originalTitle: "Dune: Part Two",
            year: 2026,
            dateLine: "2026-12-12",
            genres: ["科幻", "冒险"],
            overview: "保罗·厄崔迪与契妮携手踏入复仇之路，在天命与爱情之间做出抉择，同时直面一场足以改变整个宇宙命运的战争。",
            art: "art-07.jpg",
            poster: "poster-dune.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.1"),
                MediaRating(source: "豆瓣", value: "8.4")
            ],
            episodeCount: 1,
            runtimeMinutes: 166,
            progress: 0.62,
            progressText: "看到 01:42:10",
            cast: ["提莫西·查拉梅", "赞达亚", "丽贝卡·弗格森"],
            director: "丹尼斯·维伦纽瓦",
            region: "美国"
        ),
        MediaItem(
            id: "interstellar",
            title: "星际穿越",
            originalTitle: "Interstellar",
            year: 2026,
            dateLine: "2026-12-10",
            genres: ["科幻", "剧情"],
            overview: "地球资源枯竭，宇航员库珀与一支探险队穿越虫洞，为人类寻找新的家园，而时间与爱的距离远比想象中更远。",
            art: "art-20.jpg",
            poster: "poster-interstellar.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.4"),
                MediaRating(source: "豆瓣", value: "9.4")
            ],
            episodeCount: 1,
            runtimeMinutes: 169,
            progress: nil,
            progressText: nil,
            cast: ["马修·麦康纳", "安妮·海瑟薇", "杰西卡·查斯坦"],
            director: "克里斯托弗·诺兰",
            region: "美国"
        ),
        MediaItem(
            id: "matrix",
            title: "黑客帝国",
            originalTitle: "The Matrix",
            year: 2026,
            dateLine: "2026-12-05",
            genres: ["科幻", "动作"],
            overview: "程序员尼奥发现自己身处的世界不过是一套精密的虚拟系统，为了挣脱控制，他必须直面红色药丸之后真正的现实。",
            art: "art-13.jpg",
            poster: "poster-matrix.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.2"),
                MediaRating(source: "豆瓣", value: "9.1")
            ],
            episodeCount: 1,
            runtimeMinutes: 136,
            progress: nil,
            progressText: nil,
            cast: ["基努·里维斯", "劳伦斯·菲什伯恩", "凯瑞-安·莫斯"],
            director: "沃卓斯基姐妹",
            region: "美国"
        ),
        MediaItem(
            id: "silo",
            title: "末日地堡 第三季",
            originalTitle: "Silo",
            year: 2026,
            dateLine: "2026-12-08",
            genres: ["科幻", "悬疑"],
            overview: "地堡之外的世界依旧充满谜团，朱丽叶被发现一个新的信号，而这个信号可能意味着所有人都将失去他们最后的庇护所。",
            art: "art-19.jpg",
            poster: "poster-onboarding-silo.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.0"),
                MediaRating(source: "豆瓣", value: "8.3")
            ],
            episodeCount: 10,
            runtimeMinutes: 52,
            progress: nil,
            progressText: nil,
            cast: ["丽贝卡·弗格森", "科曼", "蒂姆·罗宾斯"],
            director: "格雷厄姆·约斯特",
            region: "美国"
        ),
        MediaItem(
            id: "frieren",
            title: "葬送的芙莉莲",
            originalTitle: "葬送のフリーレン",
            year: 2026,
            dateLine: "2026-12-01",
            genres: ["动画", "奇幻"],
            overview: "打倒魔王之后，精灵魔法师芙莉莲踏上旅程，开始重新认识那些与自己共度时间太短、却曾无比重要的人类同伴。",
            art: "art-18.jpg",
            poster: "poster-onboarding-frieren.jpg",
            ratings: [
                MediaRating(source: "豆瓣", value: "9.3"),
                MediaRating(source: "Bangumi", value: "8.7")
            ],
            episodeCount: 28,
            runtimeMinutes: 24,
            progress: nil,
            progressText: nil,
            cast: ["种崎敦美", "市之濑加那", "小林千晃"],
            director: "斋藤圭一郎",
            region: "日本"
        )
    ]

    static let trending: [MediaItem] = [
        MediaItem(
            id: "oppenheimer",
            title: "奥本海默",
            originalTitle: "Oppenheimer",
            year: 2023,
            dateLine: "2023-07-21",
            genres: ["传记", "历史"],
            overview: "原子弹之父奥本海默的故事：一位天才物理学家如何在历史的分岔路口改变世界，又在良知的拷问中走向余生。",
            art: "art-00.jpg",
            poster: "poster-oppenheimer.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "7.5"),
                MediaRating(source: "豆瓣", value: "8.9")
            ],
            episodeCount: 1,
            runtimeMinutes: 180,
            progress: nil,
            progressText: nil,
            cast: ["基里安·墨菲", "艾米莉·布朗特", "小罗伯特·唐尼"],
            director: "克里斯托弗·诺兰",
            region: "美国"
        ),
        MediaItem(
            id: "parasite",
            title: "寄生虫",
            originalTitle: "기생충",
            year: 2019,
            dateLine: "2019-05-30",
            genres: ["剧情", "惊悚"],
            overview: "住在半地下室的一家四口，用一场精心设计的骗局潜入豪宅的日常，却让两个阶层的生活再也无法回到原样。",
            art: "art-16.jpg",
            poster: "poster-parasite.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.5"),
                MediaRating(source: "豆瓣", value: "8.8")
            ],
            episodeCount: 1,
            runtimeMinutes: 132,
            progress: nil,
            progressText: nil,
            cast: ["宋康昊", "李善均", "曹汝贞"],
            director: "奉俊昊",
            region: "韩国"
        ),
        MediaItem(
            id: "darkknight",
            title: "黑暗骑士",
            originalTitle: "The Dark Knight",
            year: 2008,
            dateLine: "2008-07-18",
            genres: ["动作", "犯罪"],
            overview: "小丑的登场让哥谭陷入恐慌，蝙蝠侠不得不在守护正义与成为城市之敌的孤独之间寻找平衡。",
            art: "art-24.jpg",
            poster: "poster-darkknight.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.5"),
                MediaRating(source: "豆瓣", value: "9.3")
            ],
            episodeCount: 1,
            runtimeMinutes: 152,
            progress: nil,
            progressText: nil,
            cast: ["克里斯蒂安·贝尔", "希斯·莱杰", "艾隆·艾克哈特"],
            director: "克里斯托弗·诺兰",
            region: "美国"
        ),
        MediaItem(
            id: "got",
            title: "权力的游戏",
            originalTitle: "Game of Thrones",
            year: 2011,
            dateLine: "2011-04-17",
            genres: ["奇幻", "剧情"],
            overview: "维斯特洛大陆上，七大王国的贵族家族为铁王座明争暗斗，而在北境之外，沉睡千年的威胁正在苏醒。",
            art: "art-17.jpg",
            poster: "poster-got.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.4"),
                MediaRating(source: "豆瓣", value: "9.3")
            ],
            episodeCount: 73,
            runtimeMinutes: 57,
            progress: nil,
            progressText: nil,
            cast: ["艾米莉亚·克拉克", "基特·哈灵顿", "彼特·丁拉基"],
            director: "大卫·贝尼奥夫",
            region: "美国"
        ),
        MediaItem(
            id: "thegooddoctor",
            title: "良医",
            originalTitle: "The Good Doctor",
            year: 2017,
            dateLine: "2017-09-25",
            genres: ["医疗", "剧情"],
            overview: "患有自闭症的天才外科医生肖恩·墨菲，用独特的方式理解世界，也用自己的方式挽救了无数生命。",
            art: "art-29.jpg",
            poster: "poster-thegooddoctor.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.0"),
                MediaRating(source: "豆瓣", value: "8.8")
            ],
            episodeCount: 126,
            runtimeMinutes: 44,
            progress: nil,
            progressText: nil,
            cast: ["弗莱迪·海默", "理查德·希夫", "安东尼娅·托马斯"],
            director: "大卫·肖尔",
            region: "美国"
        ),
        MediaItem(
            id: "mandalorian",
            title: "曼达洛人",
            originalTitle: "The Mandalorian",
            year: 2019,
            dateLine: "2019-11-12",
            genres: ["科幻", "动作"],
            overview: "帝国陨落后的银河荒原里，一名独行赏金猎人接下一份看似普通的委托，却因此踏上守护「小绿人」的漫长旅途。",
            art: "art-10.jpg",
            poster: "poster-mandalorian.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.4"),
                MediaRating(source: "豆瓣", value: "9.0")
            ],
            episodeCount: 24,
            runtimeMinutes: 41,
            progress: nil,
            progressText: nil,
            cast: ["佩德罗·帕斯卡", "卡尔·威瑟斯", "吉安卡罗·埃斯波西托"],
            director: "乔恩·费儒",
            region: "美国"
        ),
        MediaItem(
            id: "breakingbad",
            title: "绝命毒师",
            originalTitle: "Breaking Bad",
            year: 2008,
            dateLine: "2008-01-20",
            genres: ["犯罪", "剧情"],
            overview: "得知自己身患绝症的化学老师沃尔特·怀特，决定利用专业知识为家人留下保障，却一步步走进了无法回头的深渊。",
            art: "art-21.jpg",
            poster: "poster-breakingbad.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.9"),
                MediaRating(source: "豆瓣", value: "9.6")
            ],
            episodeCount: 62,
            runtimeMinutes: 47,
            progress: nil,
            progressText: nil,
            cast: ["布莱恩·克兰斯顿", "亚伦·保尔", "安娜·古恩"],
            director: "文斯·吉利根",
            region: "美国"
        ),
        MediaItem(
            id: "bettercallsaul",
            title: "风骚律师",
            originalTitle: "Better Call Saul",
            year: 2015,
            dateLine: "2015-02-08",
            genres: ["犯罪", "剧情"],
            overview: "在成为索尔·古德曼之前，吉米·麦吉尔只是一个挣扎在法庭边缘的小律师，他的故事关于野心、爱情与自我。",
            art: "art-26.jpg",
            poster: "poster-bettercallsaul.jpg",
            ratings: [
                MediaRating(source: "TMDB", value: "8.7"),
                MediaRating(source: "豆瓣", value: "9.4")
            ],
            episodeCount: 63,
            runtimeMinutes: 46,
            progress: nil,
            progressText: nil,
            cast: ["鲍勃·奥登科克", "乔纳森·班克斯", "蕾亚·希霍恩"],
            director: "文斯·吉利根",
            region: "美国"
        )
    ]

    static let extras: [MediaItem] = [
        MediaItem(
            id: "doupo",
            title: "斗破苍穹",
            originalTitle: "斗破苍穹",
            year: 2017,
            dateLine: "2017-01-07",
            genres: ["动画", "奇幻"],
            overview: "「斗破苍穹」萧炎曾是家族里公认的斗气天才，年仅11岁便已经抵达了常人穷尽一生都无法修炼到的境界。可12岁那年，一场意外却让他实力尽失。三年之约后，萧炎终于在迦南学院见到了薰儿，此后他广交挚友并成立磐门；为继续提升实力以三上云岚宗为父复仇…",
            art: "art-44.jpg",
            poster: "poster-poster-119051.jpg",
            ratings: [
                MediaRating(source: "IMDb", value: "8.5"),
                MediaRating(source: "TMDB", value: "8.2"),
                MediaRating(source: "豆瓣", value: "7.9")
            ],
            episodeCount: 219,
            runtimeMinutes: 21,
            progress: nil,
            progressText: nil,
            cast: ["不一", "刘雨轩", "陈奕雯"],
            director: "顾振华",
            region: "中国"
        ),
        MediaItem(
            id: "douponianfan",
            title: "斗破苍穹年番",
            originalTitle: "斗破苍穹年番",
            year: 2022,
            dateLine: "2022-07-31",
            genres: ["动画", "奇幻"],
            overview: "「斗破苍穹年番」三年之约后，萧炎终于在迦南学院见到了薰儿，此后他广交挚友并成立磐门；为继续提升实力以三上云岚宗为父复仇…",
            art: "art-45.jpg",
            poster: "poster-poster-119051.jpg",
            ratings: [],
            episodeCount: 1,
            runtimeMinutes: 24,
            progress: nil,
            progressText: nil,
            cast: ["不一", "刘雨轩"],
            director: "顾振华",
            region: "中国"
        ),
        MediaItem(
            id: "coldwar1994",
            title: "寒战1994",
            originalTitle: "Cold War 1994",
            year: 2026,
            dateLine: "2026-05-01",
            genres: ["动作", "犯罪"],
            overview: "「寒战1994」2017年，李文彬突然失踪，与此同时，蔡元祺在英国遭到暗杀。为了查明两起事件背后的关联，刘杰辉向简奥伟…",
            art: "art-33.jpg",
            poster: "poster-darkknight.jpg",
            ratings: [
                MediaRating(source: "IMDb", value: "6.5"),
                MediaRating(source: "TMDB", value: "6.3"),
                MediaRating(source: "豆瓣", value: "6.8")
            ],
            episodeCount: 1,
            runtimeMinutes: 117,
            progress: 0.38,
            progressText: "看到 06:18",
            cast: ["郭富城", "梁家辉", "周润发"],
            director: "梁乐民",
            region: "香港（中国）/中国"
        ),
        MediaItem(
            id: "fanren",
            title: "凡人修仙传",
            originalTitle: "凡人修仙传",
            year: 2020,
            dateLine: "2020-07-25",
            genres: ["动画", "奇幻", "冒险"],
            overview: "「凡人修仙传」出身贫寒的普通少年韩立，偶然之下进入到一个江湖小门派，虽然资质平庸，但依靠自身努力和合理算计最后修炼成仙。",
            art: "art-fanren.jpg",
            poster: "poster-fanren.jpg",
            ratings: [
                MediaRating(source: "IMDb", value: "8.2"),
                MediaRating(source: "TMDB", value: "8.4"),
                MediaRating(source: "豆瓣", value: "8.7")
            ],
            episodeCount: 136,
            runtimeMinutes: 24,
            progress: nil,
            progressText: nil,
            cast: ["钱文青", "杨默", "杨天翔"],
            director: "王裕仁",
            region: "中国"
        ),
        MediaItem(
            id: "wanderingearth2",
            title: "流浪地球2",
            originalTitle: "The Wandering Earth II",
            year: 2023,
            dateLine: "2023-01-22",
            genres: ["科幻", "灾难", "冒险"],
            overview: "「流浪地球2」太阳即将毁灭，人类在地球表面建造出巨大的推进器，寻找新的家园。然而宇宙之路危机四伏，为了拯救地球，流浪地球时代的年轻人再次挺身而出。",
            art: "art-47.jpg",
            poster: "poster-interstellar.jpg",
            ratings: [
                MediaRating(source: "IMDb", value: "7.9"),
                MediaRating(source: "TMDB", value: "8.3"),
                MediaRating(source: "豆瓣", value: "8.3")
            ],
            episodeCount: 1,
            runtimeMinutes: 173,
            progress: nil,
            progressText: nil,
            cast: ["吴京", "刘德华", "李雪健"],
            director: "郭帆",
            region: "中国"
        ),
        MediaItem(
            id: "thbody",
            title: "三体",
            originalTitle: "Three-Body",
            year: 2023,
            dateLine: "2023-01-15",
            genres: ["科幻", "悬疑", "剧情"],
            overview: "「三体」纳米材料专家史强与物理学家汪淼联手调查一系列科学家异常死亡事件，逐渐揭开三体文明与地球文明之间跨越时空的博弈。",
            art: "art-48.jpg",
            poster: "poster-matrix.jpg",
            ratings: [
                MediaRating(source: "IMDb", value: "8.7"),
                MediaRating(source: "TMDB", value: "8.5"),
                MediaRating(source: "豆瓣", value: "8.7")
            ],
            episodeCount: 30,
            runtimeMinutes: 45,
            progress: nil,
            progressText: nil,
            cast: ["张鲁一", "于和伟", "陈瑾"],
            director: "杨磊",
            region: "中国"
        ),
        MediaItem(
            id: "qingyu",
            title: "庆余年",
            originalTitle: "Joy of Life",
            year: 2019,
            dateLine: "2019-11-26",
            genres: ["古装", "剧情", "喜剧"],
            overview: "「庆余年」范闲自海边小城初出茅庐，历经家族、江湖、庙堂的种种考验与锤炼，书写了一段不同寻常又酣畅淋漓的人生传奇。",
            art: "art-49.jpg",
            poster: "poster-poster-569094.jpg",
            ratings: [
                MediaRating(source: "IMDb", value: "8.0"),
                MediaRating(source: "TMDB", value: "8.2"),
                MediaRating(source: "豆瓣", value: "7.9")
            ],
            episodeCount: 46,
            runtimeMinutes: 45,
            progress: nil,
            progressText: nil,
            cast: ["张若昀", "李沁", "陈道明"],
            director: "孙皓",
            region: "中国"
        ),
        MediaItem(
            id: "guimie",
            title: "鬼灭之刃",
            originalTitle: "Demon Slayer",
            year: 2019,
            dateLine: "2019-04-06",
            genres: ["动画", "动作", "奇幻"],
            overview: "「鬼灭之刃」卖炭少年炭治郎的家人被鬼惨杀，唯一幸存的妹妹祢豆子也变成了鬼。为了让妹妹变回人类，炭治郎踏上了斩鬼之旅。",
            art: "art-50.jpg",
            poster: "poster-poster-346698.jpg",
            ratings: [
                MediaRating(source: "IMDb", value: "8.7"),
                MediaRating(source: "TMDB", value: "8.6"),
                MediaRating(source: "豆瓣", value: "9.1")
            ],
            episodeCount: 26,
            runtimeMinutes: 24,
            progress: nil,
            progressText: nil,
            cast: ["花江夏树", "鬼头明里", "下野纮"],
            director: "外崎春雄",
            region: "日本"
        )
    ]

    static let all: [MediaItem] = heroItems + trending + extras

    static func item(id: String) -> MediaItem {
        all.first(where: { $0.id == id }) ?? heroItems[0]
    }

    static var continueWatching: [WatchItem] {
        [
            WatchItem(id: "cw1", item: item(id: "dune2"), progress: 0.38, progressText: "看到 06:18", episodeText: "第 1 集"),
            WatchItem(id: "cw2", item: item(id: "frieren"), progress: 0.72, progressText: "看到 14:02", episodeText: "第 3 话")
        ]
    }

    static let modules: [LibraryModule] = [
        LibraryModule(id: "tg-rex", name: "TG 搜 Rex", subtitle: "搜索网盘资源、刷新目录缓存", version: "v1.0.3", badgeCount: 2, symbol: "tray.2.fill", tintHex: 0x3A8DDE, detail: "通过 Telegram 频道搜索网盘资源，支持关键词聚合搜索与目录缓存刷新。"),
        LibraryModule(id: "zhizhen-rex", name: "至臻 Rex", subtitle: "刷新目录缓存、高帧", version: "v1.0.3", badgeCount: 7, symbol: "square.grid.2x2.fill", tintHex: 0x8B7BE8, detail: "至臻资源聚合模块，提供高帧率片源与目录缓存刷新。"),
        LibraryModule(id: "huajuan-rex", name: "花卷 Rex", subtitle: "当前域名、刷新目录缓存", version: "v1.2.2", badgeCount: 8, symbol: "square.grid.2x2.fill", tintHex: 0x4E8FB5, detail: "花卷资源聚合模块，提供多线路高清片源。"),
        LibraryModule(id: "doll-rex", name: "玩偶 Rex", subtitle: "当前域名、刷新目录缓存", version: "v1.0.0", badgeCount: 7, symbol: "square.grid.2x2.fill", tintHex: 0x6C8DE8, detail: "玩偶资源站影视聚合模块，支持当前域名切换与目录缓存刷新。"),
        LibraryModule(id: "muou4k", name: "muou4K", subtitle: "当前域名、刷新目录缓存", version: "v1.5.5", badgeCount: 7, symbol: "square.grid.2x2.fill", tintHex: 0x9B7FE6, detail: "4K 高清资源聚合模块，支持多域名切换与缓存管理。"),
        LibraryModule(id: "calendar", name: "追剧日历", subtitle: "今 / 明日播", version: "v1.0.4", badgeCount: 6, symbol: "calendar", tintHex: 0xE8875A, detail: "今日播出与明日播出提醒，追番追剧不再错过更新。"),
        LibraryModule(id: "bangumi", name: "二次元全境聚合", subtitle: "Bangumi 追番日历", version: "v2.5.0", badgeCount: 8, symbol: "sparkles", tintHex: 0xE86E9A, detail: "聚合 Bangumi 追番日历与 Bilibili 相关数据。"),
        LibraryModule(id: "allin", name: "全球影视平台 ALL IN", subtitle: "全网热播发现", version: "v1.2.5", badgeCount: 2, symbol: "globe", tintHex: 0x4C9D7E, detail: "聚合全网热播影视内容，一站发现热门片单。")
    ]

    // MARK: - Detail page helpers

    static var people: [CastCredit] {
        var seen = Set<String>()
        var result: [CastCredit] = []
        for item in all {
            for credit in credits(for: item) where !seen.contains(credit.name) {
                seen.insert(credit.name)
                result.append(credit)
            }
        }
        return result
    }

    static func credits(for item: MediaItem) -> [CastCredit] {
        if !item.credits.isEmpty { return item.credits }
        var result: [CastCredit] = [
            CastCredit(id: "director-\(item.id)", name: item.director, role: "导演", art: nil)
        ]
        for (idx, name) in item.cast.enumerated() {
            result.append(CastCredit(id: "cast-\(item.id)-\(idx)", name: name, role: "演员", art: nil))
        }
        return result
    }

    static func seasons(for item: MediaItem) -> [MediaSeason] {
        if !item.seasons.isEmpty { return item.seasons }
        guard item.episodeCount > 1 else { return [] }
        let total = item.episodeCount
        let seasonCount = min(5, max(1, (total + 29) / 30))
        let titles = ["悔婚", "药老", "对杀", "神秘的魂殿", "黑印拍卖会", "决意"]
        var result: [MediaSeason] = []
        var remaining = total
        for s in 1...seasonCount {
            let count = s == seasonCount ? remaining : max(1, total / seasonCount)
            remaining -= count
            var episodes: [MediaEpisode] = []
            if count > 0 {
                for i in 1...count {
                    let title = titles[(i - 1) % titles.count]
                    let shortOverview = String(item.overview.prefix(46))
                    episodes.append(MediaEpisode(
                        id: "\(item.id)-s\(s)-e\(i)",
                        number: i,
                        title: title,
                        overview: "\(item.title) · 第\(s)季第\(i)集：\(shortOverview)",
                        dateLine: item.dateLine,
                        durationMinutes: item.runtimeMinutes,
                        art: item.art,
                        hasResource: false
                    ))
                }
            }
            result.append(MediaSeason(
                id: "\(item.id)-s\(s)",
                name: "第\(s)季",
                episodes: episodes,
                hasResource: false
            ))
        }
        return result
    }

    static func related(for item: MediaItem) -> [RelatedTitle] {
        if !item.related.isEmpty { return item.related }
        guard item.episodeCount == 1 else { return [] }
        let pool = Array(all.filter { $0.id != item.id && $0.episodeCount == 1 }.prefix(4))
        return pool.enumerated().map { idx, m in
            RelatedTitle(
                id: m.id,
                title: m.title,
                dateLine: m.dateLine,
                overview: m.overview,
                art: m.art,
                progressText: idx == 0 ? "看到 06:18" : nil,
                progress: idx == 0 ? 0.38 : nil
            )
        }
    }
}
