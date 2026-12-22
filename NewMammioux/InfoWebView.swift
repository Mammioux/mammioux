//
//  InfoWebVIew.swift
//  NewMammioux
//
//  Created by Teresa Van Dusen on 8/29/20.
//

import SwiftUI
import WebKit

/// Shows the WHO breastfeeding guidelines using WebKit for SwiftUI.
struct InfoWebView: View {
    private let url = URL(string: "https://www.who.int/health-topics/breastfeeding#tab=tab_2")

    var body: some View {
        WebView(url: url)
            .navigationTitle("WHO guidelines")
            .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        InfoWebView()
    }
}
