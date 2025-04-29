import SwiftUI

struct TabSelectionView: View {
    @Binding var selectedTab: String
    let contentPadding: CGFloat
    let tabs: [TabItem]

    struct TabItem {
        let id: String
        let title: String
        let systemImage: String
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    Spacer()
                    HStack(spacing: 16) {
                        ForEach(tabs, id: \.id) { tab in
                            TabButton(
                                title: tab.title,
                                systemImage: tab.systemImage,
                                isSelected: selectedTab == tab.id
                            ) {
                                selectedTab = tab.id
                                withAnimation {
                                    scrollProxy.scrollTo(tab.id, anchor: .center)
                                }
                            }
                            .id(tab.id)
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, contentPadding)
                .padding(.vertical, 10)
            }
        }
    }
}
