import AppKit
import SwiftUI

struct AboutView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme

    private var copy: AboutCopy {
        AboutCopy.make(language: settings.resolvedLanguage)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 28) {
                    hero
                        .id("aboutTop")

                    AboutValueStrip(items: copy.valueItems)
                        .frame(maxWidth: 900)

                    VStack(alignment: .leading, spacing: 24) {
                        ForEach(copy.sections) { section in
                            AboutTextSection(section: section)
                        }
                    }
                    .frame(maxWidth: 900, alignment: .leading)

                    AboutCapabilitiesGrid(items: copy.capabilities)
                        .frame(maxWidth: 900)

                    AboutQuoteBlock(copy: copy)
                        .frame(maxWidth: 900)

                    AboutAddressBlock(copy: copy)
                        .frame(maxWidth: 900)
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 30)
                .frame(maxWidth: .infinity)
            }
            .onAppear {
                DispatchQueue.main.async {
                    proxy.scrollTo("aboutTop", anchor: .top)
                }
            }
        }
        .background(pageBackground)
    }

    private var hero: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .scaledToFit()
                .frame(width: 92, height: 92)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.12), radius: 16, y: 8)

            VStack(spacing: 8) {
                Text("VmShell INC")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)

                Text(copy.heroSubtitle)
                    .font(.headline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Text(copy.heroDescription)
                    .font(.callout)
                    .lineSpacing(3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 760)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var pageBackground: some ShapeStyle {
        colorScheme == .dark
            ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor))
            : AnyShapeStyle(settings.palette.panel)
    }
}

private struct AboutValueStrip: View {
    @EnvironmentObject private var settings: AppSettings
    let items: [AboutValueItem]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 10)], spacing: 10) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: item.icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(settings.palette.accent)
                    Text(item.title)
                        .font(.callout.weight(.semibold))
                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.84)
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }
}

private struct AboutTextSection: View {
    let section: AboutSection

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(section.title)
                .font(.title3.weight(.semibold))
            ForEach(section.paragraphs, id: \.self) { paragraph in
                Text(paragraph)
                    .font(.body)
                    .lineSpacing(5)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct AboutCapabilitiesGrid: View {
    @EnvironmentObject private var settings: AppSettings
    let items: [AboutValueItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(items.first?.groupTitle ?? "Core Capabilities")
                .font(.title3.weight(.semibold))

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 9) {
                        Image(systemName: item.icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(settings.palette.accent)
                        Text(item.title)
                            .font(.headline)
                        Text(item.subtitle)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, minHeight: 154, alignment: .topLeading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
    }
}

private struct AboutQuoteBlock: View {
    @EnvironmentObject private var settings: AppSettings
    let copy: AboutCopy

    var body: some View {
        VStack(spacing: 12) {
            Text(copy.beliefTitle)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(copy.beliefLine)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(settings.palette.accent)
            Text(copy.beliefDescription)
                .font(.body)
                .lineSpacing(5)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(settings.palette.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct AboutAddressBlock: View {
    @EnvironmentObject private var settings: AppSettings
    let copy: AboutCopy

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "mappin.and.ellipse")
                .font(.title3.weight(.semibold))
                .foregroundStyle(settings.palette.accent)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 5) {
                Text("VmShell INC")
                    .font(.headline)
                Text(copy.addressTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("30 North Gould St Ste R")
                Text("Sheridan, WY 82801")
                Text("United States")
            }
            .font(.callout)

            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct AboutSection: Identifiable {
    let id = UUID()
    let title: String
    let paragraphs: [String]
}

private struct AboutValueItem: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let subtitle: String
    var groupTitle: String?
}

private struct AboutCopy {
    let heroSubtitle: String
    let heroDescription: String
    let valueItems: [AboutValueItem]
    let sections: [AboutSection]
    let capabilities: [AboutValueItem]
    let beliefTitle: String
    let beliefLine: String
    let beliefDescription: String
    let addressTitle: String

    static func make(language: AppLanguage) -> AboutCopy {
        switch language {
        case .simplifiedChinese:
            return zhHans
        case .traditionalChinese:
            return zhHant
        case .english, .system:
            return en
        }
    }

    private static let en = AboutCopy(
        heroSubtitle: "A US-Based International Technology Company",
        heroDescription: "Global digital infrastructure, cloud computing, network technology, software development, digital communications, fintech, and international digital services.",
        valueItems: [
            AboutValueItem(icon: "building.2", title: "US-Based", subtitle: "Registered in Sheridan, Wyoming"),
            AboutValueItem(icon: "network", title: "Global Infrastructure", subtitle: "Data centers, cloud platforms, and connectivity"),
            AboutValueItem(icon: "lock.shield", title: "Privacy First", subtitle: "Security, stability, transparency, and innovation")
        ],
        sections: [
            AboutSection(
                title: "Company Profile",
                paragraphs: [
                    "VmShell INC Is A US-Based International Technology Company Specializing In Global Data Center Infrastructure Construction, Cloud Computing Platforms, Network Technology Research And Development, Software Development, Digital Communications, Fintech, And International Digital Services. The Company Is Committed To Technological Innovation As Its Core Driving Force, Dedicated To Providing Stable, Secure, And Efficient Digital Infrastructure And Innovative Technology Solutions For Global Enterprise Users, Developers, Internet Professionals, And Individual Users.",
                    "With The Rapid Development Of The Global Digital Economy, Network Connectivity, Data Transmission, Digital Payments, Cross-Border Communications, And International Services Have Become Essential Components Of Modern Society. VmShell INC Has Long Been Deeply Involved In Data Center Construction, Network Architecture Optimization, Cloud Computing Resource Integration, And Software Product Development. Through Continuous Technological Investment And A Global Footprint, It Aims To Create A More Reliable Digital Service System For Its Users."
                ]
            ),
            AboutSection(
                title: "Technology And Services",
                paragraphs: [
                    "As A Technology-Driven Company, VmShell INC'S Business Covers Multiple Areas, Including Data Center And Cloud Computing Services, Network Technology And Software Development, Digital Communication Solutions, Fintech Innovation, And International Travel Digital Services. The Company Hopes To Help Global Users Connect To The World More Easily, Manage Digital Resources, And Improve Work And Life Efficiency Through The Deep Integration Of Technology And Services.",
                    "In The Networking And Software Field, VmShell INC Continuously Invests In The Research And Development Of Network Management Platforms, Operation And Maintenance Tools, Enterprise-Level Software, And Mobile Applications, Providing Professional And Efficient Tools And Solutions For Network Engineers, System Administrators, Enterprise IT Teams, And Technology Users."
                ]
            ),
            AboutSection(
                title: "Development Philosophy",
                paragraphs: [
                    "VmShell INC Consistently Adheres To The Development Philosophy Of Respecting User Privacy, Prioritizing Data Security, And Advocating For Open Technology. The Company Believes That Excellent Technology Not Only Improves Efficiency But Also Empowers Users With Greater Autonomy And Choice.",
                    "In The Future, VmShell INC Will Continue To Deepen Its Global Infrastructure Layout, Continuously Strengthen Its Software Development Capabilities, Actively Embrace Development Opportunities In Emerging Fields Such As Artificial Intelligence, Digital Communications, Fintech, And International Digital Services, And Continuously Promote Technological Innovation And Industry Integration To Create Greater Value For Global Users."
                ]
            )
        ],
        capabilities: [
            AboutValueItem(icon: "server.rack", title: "Data Centers & Cloud", subtitle: "Infrastructure construction, cloud resource integration, and stable digital service systems.", groupTitle: "Core Capabilities"),
            AboutValueItem(icon: "terminal", title: "Network & Software", subtitle: "Network management platforms, operations tools, enterprise software, and mobile applications."),
            AboutValueItem(icon: "antenna.radiowaves.left.and.right", title: "Digital Communications", subtitle: "International communication, cross-border connectivity, and mobile internet solutions."),
            AboutValueItem(icon: "creditcard", title: "Fintech", subtitle: "Digital payments, cross-border settlement, multi-currency management, and global financial services."),
            AboutValueItem(icon: "airplane.departure", title: "Travel Digital Services", subtitle: "Digital tools for international tourists, business travelers, and cross-border users."),
            AboutValueItem(icon: "shield.lefthalf.filled", title: "Security & Privacy", subtitle: "Secure, stable, transparent, and user-centered technology principles.")
        ],
        beliefTitle: "VmShell INC Firmly Believes:",
        beliefLine: "Technology Connects The World, Innovation Drives The Future.",
        beliefDescription: "We Are Committed To Becoming A Trusted Global Innovator In Digital Infrastructure, Software Technology, Digital Communications, And Fintech Services, Growing Together With Our Global Users To Embrace The New Opportunities And Challenges Of The Digital Age.",
        addressTitle: "Address"
    )

    private static let zhHans = AboutCopy(
        heroSubtitle: "一家总部位于美国的国际科技公司",
        heroDescription: "专注全球数据中心基础设施、云计算平台、网络技术研发、软件开发、数字通信、金融科技和国际数字服务。",
        valueItems: [
            AboutValueItem(icon: "building.2", title: "美国公司", subtitle: "注册地 Sheridan, Wyoming"),
            AboutValueItem(icon: "network", title: "全球基础设施", subtitle: "数据中心、云平台与网络连接"),
            AboutValueItem(icon: "lock.shield", title: "隐私优先", subtitle: "安全、稳定、透明、创新")
        ],
        sections: [
            AboutSection(
                title: "公司简介",
                paragraphs: [
                    "VmShell INC 是一家总部位于美国的国际科技公司，专注于全球数据中心基础设施建设、云计算平台、网络技术研发、软件开发、数字通信、金融科技以及国际数字服务。公司以技术创新作为核心驱动力，致力于为全球企业用户、开发者、互联网从业者以及个人用户提供稳定、安全、高效的数字基础设施和创新技术解决方案。",
                    "随着全球数字经济快速发展，网络连接、数据传输、数字支付、跨境通信和国际服务已经成为现代社会的重要组成部分。VmShell INC 长期深耕数据中心建设、网络架构优化、云计算资源整合和软件产品开发，通过持续技术投入和全球化布局，为用户打造更可靠的数字服务体系。"
                ]
            ),
            AboutSection(
                title: "技术与服务",
                paragraphs: [
                    "作为一家技术驱动型公司，VmShell INC 的业务覆盖数据中心与云计算服务、网络技术与软件开发、数字通信解决方案、金融科技创新以及国际旅行数字服务等多个领域。公司希望通过技术与服务的深度融合，帮助全球用户更轻松地连接世界、管理数字资源，并提升工作与生活效率。",
                    "在网络与软件领域，VmShell INC 持续投入网络管理平台、运维工具、企业级软件和移动应用的研发，为网络工程师、系统管理员、企业 IT 团队和技术用户提供专业、高效的工具与解决方案。公司关注网络安全、系统稳定性和用户体验，希望通过软件创新让复杂技术变得更简单、更易用。"
                ]
            ),
            AboutSection(
                title: "发展理念",
                paragraphs: [
                    "VmShell INC 始终坚持尊重用户隐私、优先保障数据安全、倡导开放技术的发展理念。公司相信，优秀的技术不仅能够提升效率，也应该赋予用户更高的自主权和选择权。无论在网络基础设施、软件开发、通信服务还是金融科技领域，VmShell INC 都将安全、稳定、透明和创新作为核心发展原则。",
                    "未来，VmShell INC 将继续深化全球基础设施布局，持续强化软件开发能力，积极拥抱人工智能、数字通信、金融科技和国际数字服务等新兴领域的发展机遇，不断推动技术创新与产业融合，为全球用户创造更大价值。"
                ]
            )
        ],
        capabilities: [
            AboutValueItem(icon: "server.rack", title: "数据中心与云计算", subtitle: "基础设施建设、云资源整合和稳定数字服务体系。", groupTitle: "核心能力"),
            AboutValueItem(icon: "terminal", title: "网络与软件", subtitle: "网络管理平台、运维工具、企业级软件和移动应用。"),
            AboutValueItem(icon: "antenna.radiowaves.left.and.right", title: "数字通信", subtitle: "国际通信、跨境连接和移动互联网解决方案。"),
            AboutValueItem(icon: "creditcard", title: "金融科技", subtitle: "数字支付、跨境结算、多币种管理和全球金融服务。"),
            AboutValueItem(icon: "airplane.departure", title: "国际旅行数字服务", subtitle: "服务国际游客、商务旅行者和跨境用户的数字工具。"),
            AboutValueItem(icon: "shield.lefthalf.filled", title: "安全与隐私", subtitle: "以安全、稳定、透明和用户自主为核心原则。")
        ],
        beliefTitle: "VmShell INC 坚信：",
        beliefLine: "Technology Connects The World, Innovation Drives The Future.",
        beliefDescription: "我们致力于成为值得信赖的全球数字基础设施、软件技术、数字通信和金融科技服务创新者，与全球用户共同成长，迎接数字时代的新机遇与新挑战。",
        addressTitle: "地址"
    )

    private static let zhHant = AboutCopy(
        heroSubtitle: "一家總部位於美國的國際科技公司",
        heroDescription: "專注全球資料中心基礎設施、雲端運算平台、網路技術研發、軟體開發、數位通訊、金融科技和國際數位服務。",
        valueItems: [
            AboutValueItem(icon: "building.2", title: "美國公司", subtitle: "註冊地 Sheridan, Wyoming"),
            AboutValueItem(icon: "network", title: "全球基礎設施", subtitle: "資料中心、雲端平台與網路連接"),
            AboutValueItem(icon: "lock.shield", title: "隱私優先", subtitle: "安全、穩定、透明、創新")
        ],
        sections: [
            AboutSection(
                title: "公司簡介",
                paragraphs: [
                    "VmShell INC 是一家總部位於美國的國際科技公司，專注於全球資料中心基礎設施建設、雲端運算平台、網路技術研發、軟體開發、數位通訊、金融科技以及國際數位服務。公司以技術創新作為核心驅動力，致力於為全球企業用戶、開發者、網際網路從業者以及個人用戶提供穩定、安全、高效的數位基礎設施和創新技術解決方案。",
                    "隨著全球數位經濟快速發展，網路連接、資料傳輸、數位支付、跨境通訊和國際服務已成為現代社會的重要組成部分。VmShell INC 長期深耕資料中心建設、網路架構最佳化、雲端運算資源整合和軟體產品開發，透過持續技術投入和全球化布局，為用戶打造更可靠的數位服務體系。"
                ]
            ),
            AboutSection(
                title: "技術與服務",
                paragraphs: [
                    "作為一家技術驅動型公司，VmShell INC 的業務覆蓋資料中心與雲端運算服務、網路技術與軟體開發、數位通訊解決方案、金融科技創新以及國際旅行數位服務等多個領域。公司希望透過技術與服務的深度融合，幫助全球用戶更輕鬆地連接世界、管理數位資源，並提升工作與生活效率。",
                    "在網路與軟體領域，VmShell INC 持續投入網路管理平台、維運工具、企業級軟體和行動應用的研發，為網路工程師、系統管理員、企業 IT 團隊和技術用戶提供專業、高效的工具與解決方案。公司關注網路安全、系統穩定性和使用者體驗，希望透過軟體創新讓複雜技術變得更簡單、更易用。"
                ]
            ),
            AboutSection(
                title: "發展理念",
                paragraphs: [
                    "VmShell INC 始終堅持尊重用戶隱私、優先保障資料安全、倡導開放技術的發展理念。公司相信，優秀的技術不僅能夠提升效率，也應該賦予用戶更高的自主權和選擇權。無論在網路基礎設施、軟體開發、通訊服務還是金融科技領域，VmShell INC 都將安全、穩定、透明和創新作為核心發展原則。",
                    "未來，VmShell INC 將繼續深化全球基礎設施布局，持續強化軟體開發能力，積極擁抱人工智慧、數位通訊、金融科技和國際數位服務等新興領域的發展機遇，不斷推動技術創新與產業融合，為全球用戶創造更大價值。"
                ]
            )
        ],
        capabilities: [
            AboutValueItem(icon: "server.rack", title: "資料中心與雲端運算", subtitle: "基礎設施建設、雲端資源整合和穩定數位服務體系。", groupTitle: "核心能力"),
            AboutValueItem(icon: "terminal", title: "網路與軟體", subtitle: "網路管理平台、維運工具、企業級軟體和行動應用。"),
            AboutValueItem(icon: "antenna.radiowaves.left.and.right", title: "數位通訊", subtitle: "國際通訊、跨境連接和行動網際網路解決方案。"),
            AboutValueItem(icon: "creditcard", title: "金融科技", subtitle: "數位支付、跨境結算、多幣種管理和全球金融服務。"),
            AboutValueItem(icon: "airplane.departure", title: "國際旅行數位服務", subtitle: "服務國際旅客、商務旅行者和跨境用戶的數位工具。"),
            AboutValueItem(icon: "shield.lefthalf.filled", title: "安全與隱私", subtitle: "以安全、穩定、透明和用戶自主為核心原則。")
        ],
        beliefTitle: "VmShell INC 堅信：",
        beliefLine: "Technology Connects The World, Innovation Drives The Future.",
        beliefDescription: "我們致力於成為值得信賴的全球數位基礎設施、軟體技術、數位通訊和金融科技服務創新者，與全球用戶共同成長，迎接數位時代的新機遇與新挑戰。",
        addressTitle: "地址"
    )
}
