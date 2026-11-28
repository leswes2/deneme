// Keyboard/EmojiPanelView.swift
import UIKit

// MARK: - Temsilci

protocol EmojiPanelViewDelegate: AnyObject {
    func emojiPanelView(_ panel: EmojiPanelView, insert emoji: String)
    /// "ABC" tuşuna basıldı; harflere dönülmeli.
    func emojiPanelViewDidRequestClose(_ panel: EmojiPanelView)
}

// MARK: - Emoji paneli

/// Klavyenin tuş alanının üstüne bindirilen emoji paneli.
final class EmojiPanelView: UIView {

    weak var delegate: EmojiPanelViewDelegate?

    // MARK: Emoji listesi

    private static let baseEmojis: String = (
        "😀😃😄😁😆😅😂🤣🥲☺️😊😇🙂🙃😉😌😍🥰😘😗😙😚😋😛😝😜🤪🤨🧐🤓😎🥸🤩🥳😏😒😞😔😟😕🙁☹️😣😖😫😩🥺😢😭😤😠😡🤬🤯😳🥵🥶😱😨😰😥😓🤗🤔🫣🤭🫢🤫🤥😶🫠😐😑😬🙄😯😦😧😮😲🥱😴🤤😪😵🤐🥴🤢🤮🤧😷🤒🤕🤑🤠😈👿👹👺🤡💩👻💀☠️👽👾🤖🎃😺😸😹😻😼😽🙀😿😾"
        + "🥹🫡🫥🫤"
        + "👋🤚🖐️✋🖖👌🤌🤏✌️🤞🫰🤟🤘🤙👈👉👆🖕👇☝️🫵👍👎✊👊🤛🤜👏🙌🫶👐🤲🤝🙏✍️💅🤳💪"
        + "🫱🫲🫳🫴🫷🫸🦾🦿🦵🦶👂🦻👃🧠🫀🫁🦷🦴👀👁️👅👄🫦💋👣"
        + "🧑👶👦👧👨👩🧓👴👵👮🕵️💂🥷👷🤴👸👳👲🧕🤵👰🤰🤱👼🎅🤶🦸🦹🧙🧚🧛🧜🧝🧞🧟💆💇🚶🏃💃🕺👯🧖🧗🤺🏇⛷️🏂🏌️🏄🚣🏊⛹️🏋️🚴🚵🤸🤼🤽🤾🤹🧘🛀🛌"
        + "❤️🧡💛💚💙💜🖤🤍🤎🩷🩵🩶💔❣️💕💞💓💗💖💘💝💟"
        + "💯💢💥💫💦💨💬💭💤✨⭐🌟🔥🌈☀️🌙⚡❄️☔"
        + "🐶🐱🐭🐹🐰🦊🐻🐼🐨🐯🦁🐮🐷🐸🐵🙈🙉🙊🐔🐧🐦🐤🦆🦅🦉🐺🐴🦄🐝🦋🐌🐞🐢🐍🐙🦀🐠🐬🐳🦈🐘🦒"
        + "🐗🦓🦌🐂🐃🐄🐎🐖🐏🐑🐐🐪🐫🦙🦘🦥🦦🦨🦡🐁🐀🐿️🦔🐇🦇🐓🦃🦚🦜🦢🦩🕊️🐊🐅🐆🦏🦛🐋🦭🐟🐡🦐🦑🦞🦪🐚🪸🐜🪲🐛🦗🕷️🦂🦟🪰🪱🦠🦎🐉🐲🦕🦖🐾"
        + "💐🌸💮🌹🥀🌺🌻🌼🌷🌱🪴🌲🌳🌴🌵🌾🌿☘️🍀🍁🍂🍃🍄🪨🌍🌎🌏🌑🌒🌓🌔🌕🌖🌗🌘🌚🌝🌞🌛🌜⛅☁️⛈️🌤️🌦️🌧️🌨️🌩️🌪️🌫️🌬️🌀☂️⛱️💧🌊☄️🌋🏔️⛰️🏝️🏜️"
        + "🍏🍎🍐🍊🍋🍌🍉🍇🍓🫐🍒🍑🥭🍍🥥🥝🍅🥑🍆🥕🌽🌶️🥔🍞🧀🥚🍳🥓🍔🍟🍕🌭🥪🌮🌯🍝🍜🍲🍣🍤🍦🍰🎂🧁🍫🍬🍭🍩🍪☕🍵🥤🍺🍷🥂"
        + "🍈🥬🥒🫑🫒🧄🧅🥜🫘🌰🫚🫛🍠🥐🥯🥖🫓🥨🥞🧇🍖🍗🥩🫔🥙🧆🥘🫕🥗🍿🧈🧂🥫🍱🍘🍙🍚🍛🍥🥠🥮🍢🍡🍧🍨🍮🍯🍼🥛🫖🍶🍾🍸🍹🍻🥃🧋🧃🧉🧊🥢🍽️🍴🥄"
        + "⚽🏀🏈⚾🎾🏐🎱🎮🎲🎯🎸🎧🎤🎬🎉🎊🎁🎈🏆🥇📱💻⌚📷💡💰💎📌📎✏️📚✉️🔑🔒🚗✈️🚀🏠⏰✅❌❗❓⚠️🆗"
        + "🏉🥏🏓🏸🏒🏑🥍🏏🥅⛳🪁🏹🎣🤿🥊🥋🎽🛹🛼🛷⛸️🥌🎿🏅🥈🥉🏵️🎗️🎫🎟️🎪🎭🎨🧵🪡🧶🪢🎼🎹🥁🪘🎷🎺🪗🎻🎰🧩♟️🎳🪀🪅🧸🪆🃏🀄🎴"
        + "🚕🚙🚌🚎🏎️🚓🚑🚒🚐🛻🚚🚛🚜🏍️🛵🚲🛴🚨🚔🚍🚘🚖🚡🚠🚟🚃🚋🚞🚝🚄🚅🚈🚂🚆🚇🚊🚉🛫🛬🛩️🛰️🛸🚁🛶⛵🚤🛥️🛳️⛴️🚢⚓⛽🚧🚦🚥🗺️🗿🗽🗼🏰🏯🏟️🎡🎢🎠⛲🏖️🏕️⛺🏡🏢🏣🏥🏦🏨🏪🏫🏬🏭🕌🛕⛪🕍🌃🌆🌇🌉🌌🌠🎆🎇"
        + "⌛⏳⏱️⏲️🕰️📞☎️📟📠🔋🪫🔌🖥️🖨️⌨️🖱️💽💾💿📀🎥📹📼🔍🔎🕯️🔦🏮📔📕📖📗📘📙📒📓📃📄📰🗞️📑🔖🏷️💴💵💶💷💳🧾✒️🖊️🖋️🖌️🖍️📝📁📂🗂️📅📆🗒️🗓️📇📈📉📊📋📍📏📐✂️🗃️🗄️🗑️🔓🔏🔐🗝️🔨🪓⛏️⚒️🛠️🗡️⚔️🛡️🔧🪛🔩⚙️🗜️⚖️🦯🔗⛓️🪝🧰🧲🪜⚗️🧪🧫🧬🔬🔭📡💉🩸💊🩹🩺🚪🛏️🛋️🪑🚽🚿🛁🪒🧴🧷🧹🧺🧻🪣🧼🪥🧽🧯🛒🚬⚰️🪦⚱️🪧🔔🔕📢📣📯🔮📿🧿🪬💈🛎️🧳"
        + "➕➖➗✖️♾️‼️⁉️〰️💱💲⚕️♻️⚜️🔱📛🔰⭕✔️☑️❇️✳️❎🔴🟠🟡🟢🔵🟣🟤⚫⚪🟥🟧🟨🟩🟦🟪🟫⬛⬜🔶🔷🔸🔹🔺🔻💠🔘🔳🔲▶️⏸️⏯️⏹️⏺️⏭️⏮️⏩⏪🔼🔽➡️⬅️⬆️⬇️↗️↘️↙️↖️↕️↔️↩️↪️🔀🔁🔂🔄🔃🎵🎶🔈🔉🔊🆕🆓🆒🆙🆚🔞📵🚫🚭🚯🚳🚷🔇♂️♀️⚧️☮️☯️☪️✝️☦️✡️🕎🔯♈♉♊♋♌♍♎♏♐♑♒♓⛎🔝🔚🔙🔛🔜🅰️🅱️🆎🅾️🆑🆘ℹ️Ⓜ️🅿️🚾♿🚻🚹🚺🚼🚮🏧🔠🔡🔢🔣🔤🔟"
        + "🏁🚩🎌🏴🏳️🏳️‍🌈🏳️‍⚧️🏴‍☠️"
    )

    /// Ülke bayrakları (ISO ülke kodlarından üretilir). Türkiye ilk sırada.
    private static let countryCodes: String = """
    TR AD AE AF AG AI AL AM AO AQ AR AS AT AU AW AX AZ BA BB BD BE BF BG BH BI BJ BL BM BN BO BQ BR BS BT BV BW BY BZ \
    CA CC CD CF CG CH CI CK CL CM CN CO CR CU CV CW CX CY CZ DE DJ DK DM DO DZ EC EE EG EH ER ES ET EU FI FJ FK FM FO FR \
    GA GB GD GE GF GG GH GI GL GM GN GP GQ GR GS GT GU GW GY HK HM HN HR HT HU ID IE IL IM IN IO IQ IR IS IT JE JM JO JP \
    KE KG KH KI KM KN KP KR KW KY KZ LA LB LC LI LK LR LS LT LU LV LY MA MC MD ME MF MG MH MK ML MM MN MO MP MQ MR MS MT \
    MU MV MW MX MY MZ NA NC NE NF NG NI NL NO NP NR NU NZ OM PA PE PF PG PH PK PL PM PN PR PS PT PW PY QA RE RO RS RU RW \
    SA SB SC SD SE SG SH SI SJ SK SL SM SN SO SR SS ST SV SX SY SZ TC TD TF TG TH TJ TK TL TM TN TO TT TV TW TZ UA UG UM \
    UN US UY UZ VA VC VE VG VI VN VU WF WS XK YE YT ZA ZM ZW
    """

    private static func flag(_ code: String) -> String {
        var result = ""
        for u in code.unicodeScalars {
            if let scalar = UnicodeScalar(0x1F1E6 + u.value - 0x41) {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    /// Tüm emojiler; aynı emoji ikinci kez eklenmez.
    private static let emojis: [String] = {
        var seen = Set<String>()
        var list: [String] = []

        for ch in baseEmojis {
            let s = String(ch)
            if seen.insert(s).inserted { list.append(s) }
        }

        let codes = countryCodes
            .split(whereSeparator: { $0 == " " || $0 == "\n" })
            .map(String.init)
        for code in codes {
            let s = flag(code)
            if !s.isEmpty, seen.insert(s).inserted { list.append(s) }
        }
        return list
    }()

    // MARK: Son kullanılanlar

    private static let recentKey = "recentEmojis"
    private static let recentLimit = 8

    private let defaults = UserDefaults(suiteName: "group.com.leswes.klavye") ?? .standard
    private var recents: [String] = []

    // MARK: Görünümler

    private let collectionView: UICollectionView
    private let recentBar = UIView()
    private var recentButtons: [UIButton] = []
    private let recentEmptyLabel = UILabel()
    private let bottomBar = UIView()
    private let abcButton = UIButton(type: .custom)

    private var settings: KeyboardSettings = .standard

    private let columns: CGFloat = 8
    private let barHeight: CGFloat = 40
    private let recentHeight: CGFloat = 38

    // MARK: Kurulum

    override init(frame: CGRect) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

        super.init(frame: frame)

        collectionView.backgroundColor = .clear
        collectionView.showsVerticalScrollIndicator = false
        collectionView.register(EmojiCell.self, forCellWithReuseIdentifier: EmojiCell.id)
        collectionView.dataSource = self
        collectionView.delegate = self

        abcButton.setTitle("ABC", for: .normal)
        abcButton.addTarget(self, action: #selector(abcTapped), for: .touchUpInside)

        collectionView.translatesAutoresizingMaskIntoConstraints = false
        recentBar.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        abcButton.translatesAutoresizingMaskIntoConstraints = false

        addSubview(collectionView)
        addSubview(recentBar)
        addSubview(bottomBar)
        bottomBar.addSubview(abcButton)

        setUpRecentBar()

        NSLayoutConstraint.activate([
            recentBar.topAnchor.constraint(equalTo: topAnchor),
            recentBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            recentBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            recentBar.heightAnchor.constraint(equalToConstant: recentHeight),

            collectionView.topAnchor.constraint(equalTo: recentBar.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),

            bottomBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottomBar.bottomAnchor.constraint(equalTo: bottomAnchor),
            bottomBar.heightAnchor.constraint(equalToConstant: barHeight),

            abcButton.leadingAnchor.constraint(equalTo: bottomBar.leadingAnchor, constant: 6),
            abcButton.centerYAnchor.constraint(equalTo: bottomBar.centerYAnchor),
            abcButton.widthAnchor.constraint(equalToConstant: 64),
            abcButton.heightAnchor.constraint(equalToConstant: barHeight - 8)
        ])

        loadRecents()
        refreshRecentBar()
        apply(settings: .standard)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) kullanılmıyor")
    }

    private func setUpRecentBar() {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        recentBar.addSubview(stack)

        for index in 0..<EmojiPanelView.recentLimit {
            let button = UIButton(type: .custom)
            button.tag = index
            button.titleLabel?.font = UIFont.systemFont(ofSize: 26)
            button.addTarget(self, action: #selector(recentTapped(_:)), for: .touchUpInside)
            recentButtons.append(button)
            stack.addArrangedSubview(button)
        }

        recentEmptyLabel.text = "veri yok (henüz emoji kullanılmadı)"
        recentEmptyLabel.font = UIFont.systemFont(ofSize: 12)
        recentEmptyLabel.textAlignment = .center
        recentEmptyLabel.translatesAutoresizingMaskIntoConstraints = false
        recentBar.addSubview(recentEmptyLabel)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: recentBar.topAnchor),
            stack.bottomAnchor.constraint(equalTo: recentBar.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: recentBar.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: recentBar.trailingAnchor),

            recentEmptyLabel.centerYAnchor.constraint(equalTo: recentBar.centerYAnchor),
            recentEmptyLabel.leadingAnchor.constraint(equalTo: recentBar.leadingAnchor, constant: 8),
            recentEmptyLabel.trailingAnchor.constraint(equalTo: recentBar.trailingAnchor, constant: -8)
        ])
    }

    // MARK: Son kullanılanları yönetme

    private func loadRecents() {
        recents = defaults.stringArray(forKey: EmojiPanelView.recentKey) ?? []
        recents = Array(recents.prefix(EmojiPanelView.recentLimit))
    }

    private func record(_ emoji: String) {
        recents.removeAll { $0 == emoji }
        recents.insert(emoji, at: 0)
        recents = Array(recents.prefix(EmojiPanelView.recentLimit))
        defaults.set(recents, forKey: EmojiPanelView.recentKey)
        refreshRecentBar()
    }

    private func refreshRecentBar() {
        for (index, button) in recentButtons.enumerated() {
            if index < recents.count {
                button.setTitle(recents[index], for: .normal)
                button.isEnabled = true
            } else {
                button.setTitle(nil, for: .normal)
                button.isEnabled = false
            }
        }
        recentEmptyLabel.isHidden = !recents.isEmpty
    }

    // MARK: Dışarıdan çağrılanlar

    /// Ayar değişince çağrılır.
    func apply(settings: KeyboardSettings) {
        self.settings = settings
        let theme = settings.theme

        backgroundColor = theme.backgroundColor.uiColor
        recentEmptyLabel.textColor = theme.keyTextColor.uiColor.withAlphaComponent(0.5)

        abcButton.backgroundColor = theme.specialKeyColor.uiColor
        abcButton.setTitleColor(theme.keyTextColor.uiColor, for: .normal)
        abcButton.setTitleColor(theme.keyTextColor.uiColor.withAlphaComponent(0.5), for: .highlighted)
        abcButton.titleLabel?.font = UIFont.systemFont(
            ofSize: max(12, CGFloat(settings.fontSize) * 0.65),
            weight: .regular
        )
        abcButton.layer.cornerRadius = CGFloat(settings.keyCornerRadius)
    }

    // MARK: Eylemler

    @objc private func abcTapped() {
        delegate?.emojiPanelViewDidRequestClose(self)
    }

    @objc private func recentTapped(_ sender: UIButton) {
        guard sender.tag < recents.count else { return }
        let emoji = recents[sender.tag]
        delegate?.emojiPanelView(self, insert: emoji)
        record(emoji)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        collectionView.collectionViewLayout.invalidateLayout()
    }
}

// MARK: - Izgara

extension EmojiPanelView: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        EmojiPanelView.emojis.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: EmojiCell.id, for: indexPath)
        if let emojiCell = cell as? EmojiCell {
            emojiCell.label.text = EmojiPanelView.emojis[indexPath.item]
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let side = floor(collectionView.bounds.width / columns)
        return CGSize(width: max(side, 1), height: max(side, 1))
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        let emoji = EmojiPanelView.emojis[indexPath.item]
        delegate?.emojiPanelView(self, insert: emoji)
        record(emoji)
    }
}

// MARK: - Hücre

private final class EmojiCell: UICollectionViewCell {

    static let id = "EmojiCell"

    let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.textAlignment = .center
        label.font = UIFont.systemFont(ofSize: 30)
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        contentView.addSubview(label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) kullanılmıyor")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = contentView.bounds
    }

    override var isHighlighted: Bool {
        didSet { contentView.alpha = isHighlighted ? 0.4 : 1 }
    }
}
