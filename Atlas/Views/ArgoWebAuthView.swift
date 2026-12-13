//
//  ArgoWebAuthView.swift
//  Atlas
//
//  Created by Francesco on 13/12/26.
//

import WebKit
import SwiftUI

struct ArgoWebAuthView: UIViewRepresentable {
    let url: URL
    let redirectURI: String
    @Binding var isLoading: Bool
    let onCallback: (URL) -> Void
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: url))
        return webView
    }
    
    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
    }
    
    private func isCallbackURL(_ url: URL) -> Bool {
        guard let target = URL(string: redirectURI) else { return false }
        
        return url.scheme?.caseInsensitiveCompare(target.scheme ?? "") == .orderedSame
            && url.host?.caseInsensitiveCompare(target.host ?? "") == .orderedSame
    }
    
    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: ArgoWebAuthView
        
        init(_ parent: ArgoWebAuthView) {
            self.parent = parent
        }
        
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            if let url = navigationAction.request.url,
               parent.isCallbackURL(url) {
                decisionHandler(.cancel)
                parent.onCallback(url)
                return
            }
            
            decisionHandler(.allow)
        }
        
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            parent.isLoading = true
        }
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            parent.isLoading = false
        }
        
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            parent.isLoading = false
        }
        
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            parent.isLoading = false
        }
    }
}
