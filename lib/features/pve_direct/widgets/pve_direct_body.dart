/// 直连表单的**页面骨架**：滚动区 + 错误条 + 主按钮。
///
/// 为什么从 `pve_direct_page.dart` 拆出（G8：新文件 ≤250 行）：那边剩下的
/// 是状态与编排（预填时序、提交分流、返回护栏），本文件只回答「这三块怎么摞」。
/// 拆开之后 TC-068 的那条几何断言（错误条在主按钮**上方**）有了一个具体的
/// 落点：两者都在 [pveDirectBody] 的同一个 `Column` 末尾，12dp 间距是它们
/// 之间唯一的距离——不存在「错误条被摆到别处」的第二种写法。
library;

import 'package:flutter/material.dart';

import '../../../core/strings/vv_strings.dart';
import '../../../core/theme/keys.dart';
import '../../../core/theme/vv_metrics.dart';
import '../../../design_system/widgets/error_banner.dart';
import 'pve_direct_sections.dart';

/// 表单主体。[error] 为 null 时不渲染错误条（TC-064 的「同屏错误条 ≤1」）。
///
/// 参数刻意不用 `ErrorEntry`：那会把 `core/strings` 的错误模型拖进排版层，
/// 而这里只需要一句已经渲染好的文案。
Widget pveDirectBody({
  required PveDirectFormHost host,
  required String? error,
  required VoidCallback? onSubmit,
}) {
  final submitting = host.submitting;
  return SafeArea(
    top: false,
    child: Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey<String>(Keys.formScroll),
            padding: const EdgeInsets.fromLTRB(
              VVSpace.pageH,
              VVSpace.s2,
              VVSpace.pageH,
              VVSpace.s4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (host.hint != null) pveHintLine(host.hint!),
                PveDirectSections(host: host),
              ],
            ),
          ),
        ),
        // 错误条**紧贴主按钮上方**（TC-068）：两者在同一个 Column 的
        // 末尾，12dp 间距是它们之间唯一的距离。
        if (error != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: VVSpace.pageH),
            child: ErrorBanner(
              keyValue: const ValueKey<String>(Keys.formErrorBanner),
              message: error,
            ),
          ),
          const SizedBox(height: VVSpace.s3),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(
            VVSpace.pageH,
            0,
            VVSpace.pageH,
            VVSpace.s4,
          ),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey<String>(Keys.btnFetchConnect),
              onPressed: submitting ? null : onSubmit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(VVSize.btnLarge),
              ),
              child: submitting
                  ? const SizedBox(
                      key: ValueKey<String>(Keys.stateRefreshing),
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(kBtnFetchConnect),
            ),
          ),
        ),
      ],
    ),
  );
}

/// 预填提示行（`k_hint_prefilled` / `k_hint_prefill_host`）。
///
/// key 挂在 `Text` 上：TC-065/066 直接读 `Text.data`，不靠 `find.text`（G4）。
Widget pveHintLine(String text) {
  return Padding(
    padding: const EdgeInsets.only(bottom: VVSpace.s3),
    child: Builder(
      builder: (context) => Text(
        text,
        key: const ValueKey<String>(Keys.formPrefillHint),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ),
  );
}