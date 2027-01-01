/// 详情页的**信息面板行**（02-ux §4.3 / D5 / D6）。
///
/// 为什么从决策表里拆出来（G8：新文件 ≤250 行）：本文件是「连接记录 → 6 行
/// 键值」的**展示映射**，决策表是「票据态 → 按钮与提示」的**状态机**。
/// 两者唯一的共同点是都被详情页读，而它们变动的理由完全不同——
/// 加一列信息不该动按钮逻辑，改阈值不该动面板。
///
/// **恒 6 行，且不含 fullscreen / usb / audio**（TC-094 / D6）：
/// 会话开关在 MVP 隐藏，改用一行 `k_hint_session_opts` 说明「后续版本开放」。
/// 顺序固定，因为焦点序列按它走（标签 → 值 → 复制）。
library;

import '../../domain/models/connection.dart';

/// 信息面板的一行（页面层再转成设计系统的 `InfoRowData`）。
///
/// 单独一个类型而不是直接用 `InfoRowData`：后者来自 `design_system/`，
/// 让纯逻辑层依赖 widget 类型会让这张表的单测必须引 `flutter`。
class InfoLine {
  const InfoLine(this.label, this.value, {this.mono = false, this.copyField});

  final String label;
  final String value;

  /// host:port / VMID / 节点名等需要等宽对齐。
  final bool mono;

  /// 可复制字段的 key 后缀（`Keys.copyKey(field)`）；null = 不可复制。
  ///
  /// **密码永远不在这里**：本文件根本不产出密码行（UX S-2 / TC-090）。
  final String? copyField;
}

/// 信息面板行的构造器集合。
abstract final class DetailInfo {
  /// 面板行数常量。页面与测试共用，避免两边各写一个 `6`。
  static const int rowCount = 6;

  /// 造 6 行。
  ///
  /// PVE 记录显示 API 端点 + 节点/VM + 用户名；手动与 `.vv` 记录显示
  /// 端点 + 代理 + 端口。`source` 决定第 3 行是「用户名」还是「代理」——
  /// 合成一行而不是固定两行，是为了让两种来源都**恒 6 行**（TC-094 的
  /// `∈{6 行}` 才不用分来源断言）。
  static List<InfoLine> lines(Connection c) {
    final pve = c.pve;
    final isPve = c.source == ConnectionSource.pve;
    final hasTarget = isPve && pve != null && !pve.hasNoHost;

    return [
      InfoLine('主机', hasTarget ? '${pve.host}:${pve.port}' : _hostPort(c),
          mono: true, copyField: 'host'),
      InfoLine(
        '节点 / VM',
        isPve && pve != null ? '${pve.node} / ${pve.vmid}' : '—',
        mono: true,
      ),
      InfoLine(
        isPve ? '用户名' : '代理',
        isPve ? (pve?.username ?? '—') : (c.proxy ?? '—'),
      ),
      const InfoLine('协议', 'SPICE'),
      InfoLine('端口', _portText(c), mono: true),
      InfoLine('来源', sourceLabel(c)),
    ];
  }

  /// 来源标签（D5：只读文本，无 SPICE/VNC 分段控件）。
  static String sourceLabel(Connection c) => switch (c.source) {
    ConnectionSource.pve => 'PVE 取票',
    ConnectionSource.vvFile => '来自 .vv',
    ConnectionSource.manual => '手动添加',
  };

  static String _hostPort(Connection c) {
    final host = c.host?.trim() ?? '';
    if (host.isEmpty) return '—';
    final port = c.effectivePort;
    return port == null ? host : '$host:$port';
  }

  static String _portText(Connection c) {
    final parts = <String>[];
    if (c.port != null) parts.add('TCP ${c.port}');
    if (c.tlsPort != null) parts.add('TLS ${c.tlsPort}');
    return parts.isEmpty ? '—' : parts.join(' · ');
  }
}