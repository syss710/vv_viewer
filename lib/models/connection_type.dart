/// 连接协议类型（v1 兼容字段）。
///
/// **真源已迁至 domain 层**：本文件仅为兼容 v1 的旧 import 路径而保留，
/// 内容是对 `lib/domain/models/connection_type.dart` 的转发。
/// PR3 删除旧模型时，把引用方改为直接 import domain 即可删除本文件。
///
/// 为什么要迁：domain 层（`Connection`）需要这个枚举，但 domain 不能反向
/// 依赖 `lib/models/`（那是 v1 遗留层，PR3 会整体删除）。若 domain 继续
/// import 旧路径，PR3 删旧模型时会连带炸掉整个 domain 层。
library;

export '../domain/models/connection_type.dart';