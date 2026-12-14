import SwiftUI
import Photos

struct SwipeView: View {
    @ObservedObject var store: PhotoStore
    var onClose: () -> Void

    @State private var offset: CGSize = .zero
    @State private var animating = false
    @State private var showZoom = false

    private let threshold: CGFloat = 110

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                header
                if let asset = store.current {
                    CardView(asset: asset)
                        .id(asset.localIdentifier)
                        .offset(x: offset.width, y: offset.height * 0.2)
                        .rotationEffect(.degrees(Double(offset.width / 25)))
                        .overlay(alignment: .top) {
                            stamp
                        }
                        .gesture(dragGesture)
                        .onTapGesture {
                            showZoom = true
                        }
                    infoText(for: asset)
                    buttons
                } else {
                    Spacer()
                    Text("Hai controllato tutte le foto! 🎉")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    Button("Chiudi") {
                        onClose()
                    }
                    .buttonStyle(.borderedProminent)
                    Spacer()
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .fullScreenCover(isPresented: $showZoom) {
            if let asset = store.current {
                ZoomView(asset: asset) {
                    showZoom = false
                }
            }
        }
    }

    // MARK: - Parti della schermata

    private var header: some View {
        HStack {
            Button("Fine") {
                onClose()
            }
            .font(.headline)
            Spacer()
            Text("\(min(store.index + 1, store.queue.count)) / \(store.queue.count)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.white.opacity(0.8))
            Spacer()
            Label("\(store.pendingDelete.count)", systemImage: "trash")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.red)
        }
        .padding(.top, 8)
    }

    private func infoText(for asset: PHAsset) -> some View {
        let dateText = asset.creationDate?.formatted(date: .long, time: .shortened) ?? "Data sconosciuta"
        return VStack(spacing: 2) {
            Text(dateText)
                .font(.subheadline)
                .foregroundStyle(.white)
            Text("Tocca la foto per ingrandirla")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private var buttons: some View {
        HStack(spacing: 36) {
            circleButton(symbol: "xmark", color: .red, size: 66) {
                fly(delete: true)
            }
            circleButton(symbol: "arrow.uturn.backward", color: .yellow, size: 50) {
                store.undo()
            }
            .disabled(store.history.isEmpty)
            .opacity(store.history.isEmpty ? 0.4 : 1)
            circleButton(symbol: "checkmark", color: .green, size: 66) {
                fly(delete: false)
            }
        }
        .padding(.bottom, 6)
    }

    private func circleButton(symbol: String, color: Color, size: CGFloat,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.4, weight: .bold))
                .foregroundStyle(color)
                .frame(width: size, height: size)
                .background(Circle().fill(Color(white: 0.15)))
                .overlay(Circle().stroke(color.opacity(0.6), lineWidth: 2))
        }
    }

    @ViewBuilder
    private var stamp: some View {
        if offset.width < -30 {
            stampLabel("ELIMINA", color: .red)
                .opacity(min(1, Double(-offset.width / threshold)))
        } else if offset.width > 30 {
            stampLabel("TIENI", color: .green)
                .opacity(min(1, Double(offset.width / threshold)))
        }
    }

    private func stampLabel(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 34, weight: .heavy))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.5)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(color, lineWidth: 4))
            .padding(.top, 30)
    }

    // MARK: - Gesti

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                if !animating {
                    offset = value.translation
                }
            }
            .onEnded { value in
                if value.translation.width < -threshold {
                    fly(delete: true)
                } else if value.translation.width > threshold {
                    fly(delete: false)
                } else {
                    withAnimation(.spring()) {
                        offset = .zero
                    }
                }
            }
    }

    private func fly(delete: Bool) {
        guard !animating, store.current != nil else { return }
        animating = true
        withAnimation(.easeIn(duration: 0.18)) {
            offset = CGSize(width: delete ? -700 : 700, height: 0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            store.decide(delete: delete)
            offset = .zero
            animating = false
        }
    }
}
