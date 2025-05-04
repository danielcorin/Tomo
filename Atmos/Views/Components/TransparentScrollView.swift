//
//  TransparentScrollView.swift
//  Atmos
//
//  Created by AI on 5/4/25.
//

import SwiftUI

struct TransparentScrollView<Content: View>: View {
    @ViewBuilder var content: Content
    
    var body: some View {
        ScrollView {
            content
        }
        .scrollIndicators(.visible)
        .scrollContentBackground(.hidden)
        .onAppear {
            // Apply custom styling on appear
            DispatchQueue.main.async {
                if let scrollView = findScrollView() {
                    configureScrollViewIndicator(scrollView)
                }
            }
        }
    }
    
    // Helper function to find the NSScrollView in the view hierarchy
    private func findScrollView() -> NSScrollView? {
        let windows = NSApplication.shared.windows
        for window in windows where window.isVisible {
            if let scrollView = findScrollView(in: window.contentView) {
                return scrollView
            }
        }
        return nil
    }
    
    // Recursively search for NSScrollView in the view hierarchy
    private func findScrollView(in view: NSView?) -> NSScrollView? {
        guard let view = view else { return nil }
        
        if let scrollView = view as? NSScrollView {
            return scrollView
        }
        
        for subview in view.subviews {
            if let scrollView = findScrollView(in: subview) {
                return scrollView
            }
        }
        
        return nil
    }
    
    // Configure the scroll view to have a transparent track
    private func configureScrollViewIndicator(_ scrollView: NSScrollView) {
        // Make the scroll track transparent
        scrollView.scrollerStyle = .overlay
        
        // Customize the vertical scroller
        if let verticalScroller = scrollView.verticalScroller {
            // Make the track transparent
            verticalScroller.scrollerStyle = .overlay
            
            // The knob (scroll thumb) will remain visible
            verticalScroller.knobStyle = .default
        }
    }
}

#Preview {
    TransparentScrollView {
        VStack(spacing: 20) {
            ForEach(0..<50, id: \.self) { i in
                Text("Item \(i)")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(8)
            }
        }
        .padding()
    }
    .frame(width: 300, height: 400)
}