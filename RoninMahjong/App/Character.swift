import Foundation

/// A playable character. Art: Resources/Characters, voices: Resources/Voices.
struct Character: Identifiable, Equatable {
    enum Line: String, CaseIterable { case riichi, ron, tsumo, pon, chi, kan, win, lose }
    enum Face: String { case neutral, happy, sad, surprised, smug, wink }

    struct Text: Equatable {
        let name: String
        let title: String
        /// In the order of `Line`.
        let lines: [String]
    }

    let id: String
    /// Light and deep background colour, and the accent for banners (0xRRGGBB).
    let light: UInt32
    let deep: UInt32
    let accent: UInt32
    let texts: [Language: Text]

    func text(_ language: Language) -> Text { texts[language] ?? texts[.en]! }
    func name(_ language: Language) -> String { text(language).name }

    func line(_ line: Line, _ language: Language) -> String {
        text(language).lines[Line.allCases.firstIndex(of: line)!]
    }

    static func == (a: Character, b: Character) -> Bool { a.id == b.id }

    /// The character with this id; somebody else's newer version may know more of them.
    static func find(_ id: String) -> Character { all.first { $0.id == id } ?? all[0] }

    static let all: [Character] = [
        Character(id: "sakura", light: 0xFFE0EA, deep: 0xF58FB0, accent: 0xE8457A, texts: [
            .en: Text(name: "Sakura", title: "Blossom of the East", lines: [
                "Riichi! Here I go~", "Ron! Thank you~", "Tsumo! Full bloom!", "Pon!", "Chi!", "Kan!", "Yay, I won!", "Mou... I won't lose next time!",
            ]),
            .zhHans: Text(name: "小樱", title: "东方之樱", lines: [
                "立直～♪", "荣和！谢谢啦～", "自摸！盛开啦！", "碰！", "吃！", "杠！", "耶，我赢啦！", "哼…下次一定！",
            ]),
            .zhHant: Text(name: "小櫻", title: "東方之櫻", lines: [
                "立直～♪", "榮和！謝謝啦～", "自摸！盛開啦！", "碰！", "吃！", "槓！", "耶，我贏啦！", "哼…下次一定！",
            ]),
            .ja: Text(name: "サクラ", title: "東の桜", lines: [
                "リーチ〜♪", "ロン！ありがと〜", "ツモ！満開だよ！", "ポン！", "チー！", "カン！", "やったー、勝ったよ！", "もう…次こそは！",
            ]),
        ]),
        Character(id: "yuki", light: 0xE8F0FF, deep: 0x8FB3EF, accent: 0x3F7FD1, texts: [
            .en: Text(name: "Yuki", title: "Snow Princess", lines: [
                "Riichi.", "Ron. As calculated.", "Tsumo.", "Pon.", "Chi.", "Kan.", "A natural result.", "Hmph. I'll remember this.",
            ]),
            .zhHans: Text(name: "雪", title: "雪之公主", lines: [
                "立直。", "荣和。不出所料。", "自摸。", "碰。", "吃。", "杠。", "干净利落的胜利。", "哼，记住了。",
            ]),
            .zhHant: Text(name: "雪", title: "雪之公主", lines: [
                "立直。", "榮和。不出所料。", "自摸。", "碰。", "吃。", "槓。", "乾淨利落的勝利。", "哼，記住了。",
            ]),
            .ja: Text(name: "ユキ", title: "雪の姫君", lines: [
                "リーチ。", "ロン。計算通り。", "ツモ。", "ポン。", "チー。", "カン。", "完璧な勝利ね。", "ふん。覚えておくわ。",
            ]),
        ]),
        Character(id: "rin", light: 0xEFE4D4, deep: 0xA3876A, accent: 0xB3262E, texts: [
            .en: Text(name: "Rin", title: "The Wandering Ronin", lines: [
                "Riichi! En garde!", "Ron! One clean cut!", "Tsumo! By my own hand.", "Pon!", "Chi!", "Kan!", "This duel is mine.", "My training was lacking.",
            ]),
            .zhHans: Text(name: "凛", title: "流浪的浪人", lines: [
                "立直！拔刀吧！", "荣和！一刀两断。", "自摸！凭我自己。", "碰！", "吃！", "杠！", "这场对决，我赢了。", "还需继续修行。",
            ]),
            .zhHant: Text(name: "凜", title: "流浪的浪人", lines: [
                "立直！拔刀吧！", "榮和！一刀兩斷。", "自摸！憑我自己。", "碰！", "吃！", "槓！", "這場對決，我贏了。", "還需繼續修行。",
            ]),
            .ja: Text(name: "リン", title: "さすらいの浪人", lines: [
                "リーチ！抜刀せよ！", "ロン！一太刀。", "ツモ！己の手で。", "ポン！", "チー！", "カン！", "この勝負、もらった。", "もっと修行せねば。",
            ]),
        ]),
        Character(id: "akane", light: 0xFFF0B0, deep: 0xFF8FB1, accent: 0xFF3D7F, texts: [
            .en: Text(name: "Akane", title: "Idol on Stage", lines: [
                "Riichi☆ Watch me shine!", "Ron! Encore!", "Tsumo☆ Yay!", "Pon pon!", "Chi!", "Kan!", "Thank you, everyone!", "The show goes on!",
            ]),
            .zhHans: Text(name: "茜", title: "舞台偶像", lines: [
                "立直☆ 看我闪耀！", "荣和！安可！", "自摸☆！", "碰碰！", "吃～！", "杠！", "谢谢大家！", "演出还要继续！",
            ]),
            .zhHant: Text(name: "茜", title: "舞台偶像", lines: [
                "立直☆ 看我閃耀！", "榮和！安可！", "自摸☆！", "碰碰！", "吃～！", "槓！", "謝謝大家！", "演出還要繼續！",
            ]),
            .ja: Text(name: "アカネ", title: "ステージのアイドル", lines: [
                "リーチ☆ 輝いちゃう！", "ロン！アンコール！", "ツモ☆！", "ポンポン！", "チー〜！", "カン！", "みんな、ありがとー！", "ショーは続くよ！",
            ]),
        ]),
        Character(id: "mei", light: 0xEFE6FF, deep: 0xA98AD8, accent: 0x6B35A8, texts: [
            .en: Text(name: "Mei", title: "The Strategist", lines: [
                "Riichi. Can you read me?", "Ron. You fell for it.", "Tsumo. Q.E.D.", "Pon.", "Chi.", "Kan.", "All according to plan.", "Interesting data.",
            ]),
            .zhHans: Text(name: "美", title: "军师", lines: [
                "立直。你看得穿吗？", "荣和。你中计了。", "自摸。证毕。", "碰。", "吃。", "杠。", "一切尽在掌握。", "有意思的数据。",
            ]),
            .zhHant: Text(name: "美", title: "軍師", lines: [
                "立直。你看得穿嗎？", "榮和。你中計了。", "自摸。證畢。", "碰。", "吃。", "槓。", "一切盡在掌握。", "有意思的數據。",
            ]),
            .ja: Text(name: "メイ", title: "軍師", lines: [
                "リーチ。読めるかしら？", "ロン。罠にかかったわね。", "ツモ。証明終了。", "ポン。", "チー。", "カン。", "すべて計画通り。", "興味深いデータね。",
            ]),
        ]),
        Character(id: "hana", light: 0xFFF6D8, deep: 0xFFC38A, accent: 0xF06A8A, texts: [
            .en: Text(name: "Hana", title: "Café Sweetheart", lines: [
                "Riichi~ cheer for me ♡", "Ron~ sorry? ♡", "Tsumo~ yay!", "Pon~", "Chi~", "Kan~", "Treats are on me ♡", "Aww, so close~",
            ]),
            .zhHans: Text(name: "花", title: "咖啡店招牌娘", lines: [
                "立直～ 要为我加油哦♡", "荣和～ 抱歉啦♡", "自摸～！", "碰～", "吃～", "杠～", "我请客哦♡", "哎呀，就差一点～",
            ]),
            .zhHant: Text(name: "花", title: "咖啡店招牌娘", lines: [
                "立直～ 要為我加油哦♡", "榮和～ 抱歉啦♡", "自摸～！", "碰～", "吃～", "槓～", "我請客哦♡", "哎呀，就差一點～",
            ]),
            .ja: Text(name: "ハナ", title: "カフェの看板娘", lines: [
                "リーチ〜 応援してね♡", "ロン〜 ごめんね♡", "ツモ〜！", "ポン〜", "チー〜", "カン〜", "おごってあげる♡", "あとちょっとだったのに〜",
            ]),
        ]),
        Character(id: "kaede", light: 0xFFE8D0, deep: 0xF0915A, accent: 0xD0213A, texts: [
            .en: Text(name: "Kaede", title: "Shrine Fox", lines: [
                "Riichi~ fufu.", "Ron! Tricked you~", "Tsumo! The gods smile.", "Pon!", "Chi!", "Kan!", "Offerings accepted~", "Kon... unlucky.",
            ]),
            .zhHans: Text(name: "枫", title: "神社之狐", lines: [
                "立直～ 呵呵。", "荣和！被骗了吧～", "自摸！神明保佑。", "碰！", "吃！", "杠！", "供品我收下啦～", "呜…运气不好。",
            ]),
            .zhHant: Text(name: "楓", title: "神社之狐", lines: [
                "立直～ 呵呵。", "榮和！被騙了吧～", "自摸！神明保佑。", "碰！", "吃！", "槓！", "供品我收下啦～", "嗚…運氣不好。",
            ]),
            .ja: Text(name: "カエデ", title: "社の狐", lines: [
                "リーチ〜 ふふっ。", "ロン！化かされたね〜", "ツモ！神様が微笑んだ。", "ポン！", "チー！", "カン！", "お供え、いただきます〜", "コン…ついてないなぁ。",
            ]),
        ]),
        Character(id: "aoi", light: 0xD8F6F3, deep: 0x6CC7D6, accent: 0x1F8A9C, texts: [
            .en: Text(name: "Aoi", title: "Sea Breeze", lines: [
                "Riichi, I guess.", "Ron~ nice.", "Tsumo. Take it easy.", "Pon.", "Chi.", "Kan.", "Smooth sailing.", "Eh, whatever.",
            ]),
            .zhHans: Text(name: "葵", title: "海风", lines: [
                "立直吧。", "荣和～ 不错。", "自摸。悠哉悠哉。", "碰。", "吃。", "杠。", "一帆风顺。", "嘛，算了。",
            ]),
            .zhHant: Text(name: "葵", title: "海風", lines: [
                "立直吧。", "榮和～ 不錯。", "自摸。悠哉悠哉。", "碰。", "吃。", "槓。", "一帆風順。", "嘛，算了。",
            ]),
            .ja: Text(name: "アオイ", title: "潮風", lines: [
                "リーチ、かな。", "ロン〜 いいね。", "ツモ。のんびりと。", "ポン。", "チー。", "カン。", "順風満帆。", "ま、いっか。",
            ]),
        ]),
    ]
}
