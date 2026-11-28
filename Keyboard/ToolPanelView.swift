// Keyboard/ToolPanelView.swift
import UIKit

// MARK: - Temsilci

protocol ToolPanelViewDelegate: AnyObject {
    /// Panelden seçilen metni yazar.
    func toolPanelView(_ panel: ToolPanelView, insert text: String)
    /// Seçili yazıyı verilen dönüşümle değiştirir (Aa ve Süslü araçları).
    func toolPanelView(_ panel: ToolPanelView, transformSelectionWith transform: @escaping (String) -> String)
    /// Paneli kapat.
    func toolPanelViewDidRequestClose(_ panel: ToolPanelView)
}

// MARK: - Satır verisi

private struct PanelItem {
    enum Action {
        case insert(String)
        case transform((String) -> String)
    }

    var title: String
    var subtitle: String?
    var action: Action
    var clipID: UUID?
    var isPinned: Bool = false
}

// MARK: - Hücre

private final class PanelCell: UICollectionViewCell {

    static let reuseID = "PanelCell"

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let pinButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private let textStack = UIStackView()
    private var trailingConstraint: NSLayoutConstraint!

    var onPin: (() -> Void)?
    var onDelete: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        contentView.layer.masksToBounds = true

        titleLabel.numberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.font = UIFont.systemFont(ofSize: 12)
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail

        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.alignment = .fill
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(subtitleLabel)
        contentView.addSubview(textStack)

        pinButton.translatesAutoresizingMaskIntoConstraints = false
        pinButton.addAction(UIAction { [weak self] _ in
            self?.onPin?()
        }, for: .touchUpInside)
        contentView.addSubview(pinButton)

        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.setImage(UIImage(systemName: "trash"), for: .normal)
        deleteButton.accessibilityLabel = "Sil"
        deleteButton.addAction(UIAction { [weak self] _ in
            self?.onDelete?()
        }, for: .touchUpInside)
        contentView.addSubview(deleteButton)

        trailingConstraint = textStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10)

        NSLayoutConstraint.activate([
            textStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
            trailingConstraint,
            textStack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            textStack.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 2),

            pinButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),
            pinButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            pinButton.widthAnchor.constraint(equalToConstant: 34),
            pinButton.heightAnchor.constraint(equalToConstant: 34),

            deleteButton.trailingAnchor.constraint(equalTo: pinButton.leadingAnchor, constant: -2),
            deleteButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            deleteButton.widthAnchor.constraint(equalToConstant: 34),
            deleteButton.heightAnchor.constraint(equalToConstant: 34)
        ])
    }

    override var isHighlighted: Bool {
        didSet { contentView.alpha = isHighlighted ? 0.6 : 1 }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onPin = nil
        onDelete = nil
    }

    fileprivate func configure(item: PanelItem, isGrid: Bool, settings: KeyboardSettings) {
        let theme = settings.theme
        let textColor = theme.keyTextColor.uiColor
        let neon = theme.neonColorA.uiColor

        contentView.backgroundColor = theme.keyColor.uiColor
        contentView.layer.cornerRadius = CGFloat(settings.keyCornerRadius)

        if settings.neonEnabled {
            contentView.layer.borderWidth = 1
            contentView.layer.borderColor = neon
                .withAlphaComponent(0.2 + 0.5 * CGFloat(settings.neonIntensity)).cgColor
        } else {
            contentView.layer.borderWidth = 0
            contentView.layer.borderColor = nil
        }

        titleLabel.text = item.title
        titleLabel.textColor = textColor
        titleLabel.textAlignment = isGrid ? .center : .left
        titleLabel.numberOfLines = isGrid ? 1 : 2
        titleLabel.font = isGrid
            ? UIFont.systemFont(ofSize: 22)
            : UIFont.systemFont(ofSize: 15, weight: .medium)

        subtitleLabel.text = item.subtitle
        subtitleLabel.textColor = textColor.withAlphaComponent(0.6)
        subtitleLabel.isHidden = (item.subtitle == nil)

        let showsPin = (item.clipID != nil)
        pinButton.isHidden = !showsPin
        deleteButton.isHidden = !showsPin
        trailingConstraint.constant = showsPin ? -76 : -10
        if showsPin {
            let name = item.isPinned ? "pin.fill" : "pin"
            pinButton.setImage(UIImage(systemName: name), for: .normal)
            pinButton.tintColor = item.isPinned ? neon : textColor.withAlphaComponent(0.5)
            pinButton.accessibilityLabel = item.isPinned ? "Sabitlemeyi kaldır" : "Sabitle"
            deleteButton.tintColor = UIColor.systemRed.withAlphaComponent(0.8)
        }
    }
}

// MARK: - Panel

/// Araç çubuğundan seçilen aracın içeriğini gösteren panel.
final class ToolPanelView: UIView {

    weak var delegate: ToolPanelViewDelegate?

    private(set) var currentTool: KeyboardTool?

    private var settings = KeyboardSettings.standard
    private var items: [PanelItem] = []
    private var lastWidth: CGFloat = 0

    private let headerView = UIView()
    private let titleLabel = UILabel()
    private let closeButton = UIButton(type: .system)
    private let plusButton = UIButton(type: .system)
    private let emptyLabel = UILabel()
    private let collectionView: UICollectionView

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "d MMM HH:mm"
        return formatter
    }()

    override init(frame: CGRect) {
        let layout = UICollectionViewFlowLayout()
        layout.sectionInset = UIEdgeInsets(top: 4, left: 8, bottom: 8, right: 8)
        layout.minimumLineSpacing = 6
        layout.minimumInteritemSpacing = 6
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        let layout = UICollectionViewFlowLayout()
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(coder: coder)
        setUp()
    }

    // MARK: Kurulum

    private func setUp() {
        headerView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(headerView)

        titleLabel.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(titleLabel)

        closeButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        closeButton.accessibilityLabel = "Kapat"
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.delegate?.toolPanelViewDidRequestClose(self)
        }, for: .touchUpInside)
        headerView.addSubview(closeButton)

        plusButton.setImage(UIImage(systemName: "plus.circle.fill"), for: .normal)
        plusButton.accessibilityLabel = "Panodaki yazıyı geçmişe ekle"
        plusButton.translatesAutoresizingMaskIntoConstraints = false
        plusButton.isHidden = true
        plusButton.addAction(UIAction { [weak self] _ in
            self?.addFromSystemClipboard()
        }, for: .touchUpInside)
        headerView.addSubview(plusButton)

        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.alwaysBounceVertical = true
        collectionView.register(PanelCell.self, forCellWithReuseIdentifier: PanelCell.reuseID)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(collectionView)

        emptyLabel.font = UIFont.systemFont(ofSize: 14)
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: topAnchor),
            headerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            headerView.heightAnchor.constraint(equalToConstant: 34),

            titleLabel.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 12),
            titleLabel.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),

            closeButton.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -6),
            closeButton.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 34),
            closeButton.heightAnchor.constraint(equalToConstant: 34),

            plusButton.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -2),
            plusButton.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
            plusButton.widthAnchor.constraint(equalToConstant: 34),
            plusButton.heightAnchor.constraint(equalToConstant: 34),

            collectionView.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 12),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 20),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -20)
        ])

        refreshColors()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.width != lastWidth {
            lastWidth = bounds.width
            collectionView.collectionViewLayout.invalidateLayout()
        }
    }

    // MARK: Genel metotlar

    /// Ayarlar değişince çağrılır.
    func apply(settings newSettings: KeyboardSettings) {
        settings = newSettings
        refreshColors()
        collectionView.reloadData()
    }

    /// Bir aracın içeriğini gösterir.
    func show(tool: KeyboardTool) {
        currentTool = tool
        titleLabel.text = ToolPanelView.panelTitle(for: tool)
        plusButton.isHidden = (tool != .clipboard)
        reload()
        collectionView.setContentOffset(.zero, animated: false)
    }

    /// Veri dosyalarını yeniden okur.
    func reload() {
        guard let tool = currentTool else { return }
        items = ToolPanelView.makeItems(for: tool)
        emptyLabel.text = ToolPanelView.emptyText(for: tool)
        emptyLabel.isHidden = !items.isEmpty
        collectionView.reloadData()
    }

    // MARK: Pano ekleme

    /// iPhone panosundaki yazıyı pano geçmişine ekler.
    private func addFromSystemClipboard() {
        let text = UIPasteboard.general.string ?? ""
        if ClipboardStore.add(text) {
            reload()
            collectionView.setContentOffset(.zero, animated: false)
        } else {
            flashTitle("Eklenemedi (pano boş veya kayıt hatası)")
        }
    }

    /// Başlıkta kısa bir mesaj gösterir, sonra eski başlığa döner.
    private func flashTitle(_ message: String) {
        guard let tool = currentTool else { return }
        titleLabel.text = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self = self, self.currentTool == tool else { return }
            self.titleLabel.text = ToolPanelView.panelTitle(for: tool)
        }
    }

    // MARK: Görünüm

    private func refreshColors() {
        let theme = settings.theme
        let textColor = theme.keyTextColor.uiColor
        backgroundColor = theme.backgroundColor.uiColor
        titleLabel.textColor = textColor.withAlphaComponent(0.8)
        closeButton.tintColor = textColor.withAlphaComponent(0.6)
        plusButton.tintColor = theme.neonColorA.uiColor
        emptyLabel.textColor = textColor.withAlphaComponent(0.6)
    }

    private var isGridMode: Bool {
        currentTool == .symbols
    }

    // MARK: İçerik üretimi

    private static func panelTitle(for tool: KeyboardTool) -> String {
        switch tool {
        case .notes: return "Notlar"
        case .clipboard: return "Pano geçmişi"
        case .quickText: return "Hızlı yazılar"
        case .symbols: return "Semboller"
        case .dateTime: return "Tarih ve saat"
        case .caseChange: return "Harf çevir (seçili yazı)"
        case .fancy: return "Süslü yazı (seçili yazı)"
        }
    }

    private static func emptyText(for tool: KeyboardTool) -> String {
        switch tool {
        case .notes: return "Henüz not yok."
        case .clipboard: return "Pano geçmişi boş."
        case .quickText: return "Henüz hızlı yazı yok."
        case .symbols: return "Sembol çekmecesi boş."
        default: return ""
        }
    }

    private static func makeItems(for tool: KeyboardTool) -> [PanelItem] {
        switch tool {

        case .notes:
            return NotesStore.load().map { note in
                PanelItem(
                    title: note.text,
                    subtitle: dateFormatter.string(from: note.date),
                    action: .insert(note.text)
                )
            }

        case .clipboard:
            let all = ClipboardStore.load()
            let ordered = all.filter { $0.isPinned } + all.filter { !$0.isPinned }
            return ordered.map { clip in
                PanelItem(
                    title: clip.text,
                    subtitle: dateFormatter.string(from: clip.date),
                    action: .insert(clip.text),
                    clipID: clip.id,
                    isPinned: clip.isPinned
                )
            }

        case .quickText:
            return QuickTextStore.load().map { quick in
                PanelItem(
                    title: quick.title,
                    subtitle: quick.text,
                    action: .insert(quick.text)
                )
            }

        case .symbols:
            return SymbolStore.load().map { symbol in
                PanelItem(title: symbol, subtitle: nil, action: .insert(symbol))
            }

        case .dateTime:
            let now = Date()
            return DateTimeFormat.allCases.map { format in
                let text = format.string(for: now)
                return PanelItem(title: format.title, subtitle: text, action: .insert(text))
            }

        case .caseChange:
            return CaseMode.allCases.map { mode in
                PanelItem(
                    title: mode.title,
                    subtitle: "Örnek: " + mode.apply(to: "merhaba dünya"),
                    action: .transform({ mode.apply(to: $0) })
                )
            }

        case .fancy:
            return FancyStyle.allCases.map { style in
                PanelItem(
                    title: style.title,
                    subtitle: style.apply(to: "Merhaba 123"),
                    action: .transform({ style.apply(to: $0) })
                )
            }
        }
    }
}

// MARK: - Liste verisi ve dokunuş

extension ToolPanelView: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: PanelCell.reuseID,
            for: indexPath
        )
        guard let panelCell = cell as? PanelCell, indexPath.item < items.count else { return cell }

        let item = items[indexPath.item]
        panelCell.configure(item: item, isGrid: isGridMode, settings: settings)
        panelCell.onPin = { [weak self] in
            guard let self = self, let id = item.clipID else { return }
            ClipboardStore.togglePin(id: id)
            self.reload()
        }
        panelCell.onDelete = { [weak self] in
            guard let self = self, let id = item.clipID else { return }
            ClipboardStore.delete(id: id)
            self.reload()
        }
        return panelCell
    }

    func collectionView(_ collectionView: UICollectionView,
                        didSelectItemAt indexPath: IndexPath) {
        guard indexPath.item < items.count else { return }
        let item = items[indexPath.item]

        switch item.action {
        case .insert(let text):
            delegate?.toolPanelView(self, insert: text)
            if currentTool != .symbols {
                delegate?.toolPanelViewDidRequestClose(self)
            }
        case .transform(let transform):
            delegate?.toolPanelView(self, transformSelectionWith: transform)
            delegate?.toolPanelViewDidRequestClose(self)
        }
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        if isGridMode {
            return CGSize(width: 44, height: 44)
        }
        let width = max(collectionView.bounds.width - 16, 0)
        let hasSubtitle = indexPath.item < items.count && items[indexPath.item].subtitle != nil
        return CGSize(width: width, height: hasSubtitle ? 56 : 44)
    }
}
