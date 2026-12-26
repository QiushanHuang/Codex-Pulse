import SwiftUI

struct QuotaResetCard:View {
    @ObservedObject var model:PulseModel
    @State private var confirming=false
    @State private var confirmedAccount=""
    @State private var requestID=""
    @State private var retrying=false
    @State private var confirmationSummary=""
    private var snapshot:PulseSnapshot {model.snapshot}
    private var stale:Bool { !model.running || snapshot.stale }
    @Environment(\.pulseStyle) private var theme
    @Environment(\.quotaPrecision) private var precision
    private var quotaSummary:String {
        guard !stale,!snapshot.mainWindows.isEmpty else{return L("等待最新额度", "Waiting for updated quota")}
        return snapshot.mainWindows.map { window in
            let amount = precision.percent(window.remaining)
            return L("\(window.displayLabel)剩余 \(amount)", "\(window.displayLabel) · \(amount) remaining")
        }.joined(separator: " · ")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Text(L("余额与重置券", "Credits and reset vouchers")).font(.headline)
                PulseInfo(title:L("余额与重置券", "Credits and reset vouchers"),message:L("Credit 是套餐外用量点数。重置券用于恢复符合条件的套餐窗口，不会增加 Credit 余额。重置结果以服务返回为准；超时后保留同一请求编号，不会自动发起新的重置。", "Credits cover usage beyond the plan. A voucher resets eligible plan windows without adding credits. The service confirms the result. If a request times out, Pulse keeps the original request ID and waits for you to retry."))
                Spacer()
                resetAction
            }
            HStack(alignment:.top,spacing:24) {
                VStack(alignment:.leading,spacing:7) {
                    Label(L("Credit 余额", "Credit balance"),systemImage:"circle.grid.2x2").font(.callout).foregroundStyle(.secondary)
                    Text(snapshot.credits?.display(fresh:!stale) ?? "—")
                        .font(.system(size:30,weight:.semibold,design:.rounded)).monospacedDigit().foregroundStyle(theme.companion)
                }.frame(maxWidth:.infinity,alignment:.leading)
                Divider()
                VStack(alignment:.leading,spacing:7) {
                    Label(L("可用重置次数", "Available resets"),systemImage:"arrow.counterclockwise").font(.callout).foregroundStyle(.secondary)
                    Text(stale ? "—":snapshot.resetCredits.map { count in L("\(count) 次", "\(count)") } ?? "—")
                        .font(.system(size:30,weight:.semibold,design:.rounded)).monospacedDigit().foregroundStyle(theme.accent)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.fixedSize(horizontal:false,vertical:true)
            if let vouchers=snapshot.resetVouchers,!vouchers.isEmpty {
                DisclosureGroup(L("重置券有效期", "Voucher expiration dates")) {
                    ForEach(Array(vouchers.sorted{($0.expiresAt ?? .infinity)<($1.expiresAt ?? .infinity)}.prefix(5).enumerated()),id:\.element.id) {index,voucher in
                        HStack {
                            Text(L("重置券 \(index+1)", "Voucher \(index+1)"))
                            Spacer()
                            if let expiry=voucher.expiresAt {
                                if expiry>Date().timeIntervalSince1970 {
                                    let date = Date(timeIntervalSince1970: expiry)
                                        .formatted(.dateTime.locale(PulseL10n.locale).month().day().hour().minute())
                                    Text(L("\(date) 到期", "Expires \(date)"))
                                } else {Text(L("已到期 · 等待服务刷新", "Expired · Awaiting update")).foregroundStyle(.orange)}
                            } else {Text(L("服务未提供有效期", "Expiration date unavailable")).foregroundStyle(.secondary)}
                        }.font(.callout).padding(.top, 5)
                    }
                }.font(.callout)
            } else if (snapshot.resetCredits ?? 0)>0 {
                Text(L("已取得可用次数，服务暂未提供重置券有效期。", "The service returned the reset count without voucher expiration dates.")).font(.caption).foregroundStyle(.secondary)
            }
            if let result=model.resetResult,result.accountKey==snapshot.accountKey {
                Text(PulseL10n.message(result.message)).font(.callout).foregroundStyle(result.succeeded ? theme.accent:result.uncertain ? Color.orange:.secondary)
                    .fixedSize(horizontal:false,vertical:true)
            }
        }.workbenchCard()
        .environment(\.locale, PulseL10n.locale)
        .alert(retrying ? L("确认上一次重置结果？", "Check the previous reset?"):L("使用 1 次重置机会？", "Use one reset voucher?"),isPresented:$confirming) {
            Button(L("取消", "Cancel"),role:.cancel) {}
            Button(retrying ? L("确认同次重试", "Retry same request"):L("确认重置", "Confirm reset"),role:.destructive) {
                model.useQuotaReset(accountKey:confirmedAccount,requestID:requestID)
            }
        } message: {
            Text(retrying ? L("上一次结果未确认。本次沿用相同请求编号，不会重复兑换已成功使用的重置券。", "The previous result is unconfirmed. This retry uses the same request ID so a redeemed voucher won’t be used twice."):L("\(confirmationSummary)。将使用当前账号的 1 次重置机会，由服务选择可用重置券并重置符合条件的套餐窗口。此操作不会增加 Credit 余额。", "\(confirmationSummary). The service will use one available voucher from your current account to reset eligible plan windows. Your credit balance won’t increase."))
        }
    }

    private var resetAction: some View {
        HStack(spacing:12) {
            Button {
                guard let key=snapshot.accountKey else{return}
                confirmedAccount=key
                confirmationSummary=quotaSummary
                retrying=model.pendingResetID != nil
                requestID=model.pendingResetID ?? UUID().uuidString.lowercased()
                confirming=true
            } label: {
                Label(model.resetBusy ? L("正在处理…", "Processing…"):model.pendingResetID != nil ? L("重试同次操作", "Retry same request"):L("使用 1 次重置机会", "Use one voucher"),systemImage:"arrow.counterclockwise")
            }.buttonStyle(.bordered).disabled(model.isPreview || !model.resetReady)
                .help(model.resetReady ? L("使用前会显示确认信息", "You’ll be asked to confirm before redeeming a voucher."):L("请检查账号、监控和额度状态；操作进行中不可重复提交", "Check your account, monitoring, and quota status. Wait for any pending request to finish."))
            if model.resetBusy {ProgressView().controlSize(.small)}
        }
    }
}
