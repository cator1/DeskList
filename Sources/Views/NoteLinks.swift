import AppKit
import SwiftUI

struct NoteLinks: View {
  let text: String
  var body: some View {
    ForEach(References.urls(text), id: \.self) { url in
      Button {
        References.open(url)
      } label: {
        HStack(spacing: 6) {
          Image(systemName: url.isFileURL ? "folder" : "arrow.up.right.square")
          Text(url.isFileURL ? url.lastPathComponent : url.absoluteString)
            .lineLimit(1).truncationMode(.middle)
        }.font(.system(size: 12, weight: .medium)).foregroundStyle(accent)
      }
    }
  }
}
