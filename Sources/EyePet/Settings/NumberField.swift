import SwiftUI

/// 숫자 입력칸 + 위아래 버튼
struct NumberField: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    var body: some View {
        HStack(spacing: 2) {
            TextField("", value: $value, format: .number)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(width: 44)
            Stepper("", value: $value, in: range, step: step)
                .labelsHidden()
        }
    }
}
