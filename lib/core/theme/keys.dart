/// 组件与页面 key 常量。
///
/// **为什么集中一处**：G4 要求 `find.text` 归零、G5 要求 `find.byKey` 单调不降。
/// 测试必须靠稳定 key 定位而不是文案（文案会改、要国际化），所以 key 字符串一旦
/// 被测试引用就是契约，散落在各处会漂移。这里用 `k` 前缀与普通变量区分。
///
/// 命名规范：**Dart 常量名用 lowerCamelCase**（满足 `constant_identifier_names`），
/// **字符串值用 `k_<域>_<语义>` 全小写下划线**（与 03-ui-design §6 状态表一致，
/// 且测试里 grep 字符串比 grep 标识符更直观）。
abstract final class Keys {
  // ---- 页面 ----
  static const pageLibrary = 'k_page_library';
  static const pageDetail = 'k_page_detail';
  static const pagePveForm = 'k_page_pve_form';
  static const pageSettings = 'k_page_settings';

  // ---- 连接库 ----
  static const libraryTitle = 'k_library_title';
  static const libraryList = 'k_library_list';
  static const libraryEmpty = 'k_library_empty';
  static const libraryAdd = 'k_library_add';
  static const libraryFilterBar = 'k_library_filter_bar';
  static const libraryGroupToday = 'k_library_group_today';
  static const libraryGroupEarlier = 'k_library_group_earlier';

  /// 单行连接：`k_connection_row_<id>`，由 [connectionRowKey] 生成
  static String connectionRowKey(String id) => 'k_connection_row_$id';

  /// 单行圆形连接钮：`k_connection_go_<id>`
  static String connectionGoKey(String id) => 'k_connection_go_$id';

  // ---- 筛选 chips ----
  static const chipAll = 'k_chip_all';
  static const chipPve = 'k_chip_pve';
  static const chipManual = 'k_chip_manual';

  // ---- 详情页 ----
  static const detailTitle = 'k_detail_title';
  static const detailBadge = 'k_detail_badge';
  static const detailTicketCard = 'k_detail_ticket_card';
  static const detailTicketMeter = 'k_detail_ticket_meter';
  static const detailTicketCountdown = 'k_detail_ticket_countdown';
  static const detailInfoPanel = 'k_detail_info_panel';
  static const detailMore = 'k_detail_more';
  static const detailPrimaryBtn = 'k_detail_primary_btn';

  // ---- 状态 chip（03-ui-design §6 联动表）----
  static const stateReady = 'k_state_ready';
  static const stateNeedsLogin = 'k_state_needs_login';
  static const stateValid = 'k_state_valid';
  static const stateExpiring = 'k_state_expiring';
  static const stateExpired = 'k_state_expired';
  static const stateRefreshing = 'k_state_refreshing';
  static const stateFailed = 'k_state_failed';

  // ---- 主按钮文案（5 态）----
  static const btnConnect = 'k_btn_connect';
  static const btnLoginConnect = 'k_btn_login_connect';
  static const btnRefetchConnect = 'k_btn_refetch_connect';
  static const btnRetry = 'k_btn_retry';
  static const btnReloginConnect = 'k_btn_relogin_connect';

  // ---- 提示行 ----
  static const hintPrefetch = 'k_hint_prefetch';
  static const hintExpiring = 'k_hint_expiring';
  static const hintSessionOpts = 'k_hint_session_opts';

  // ---- 表单 ----
  static const formGroupTarget = 'k_form_group_target';
  static const formGroupAuth = 'k_form_group_auth';
  static const formGroupVm = 'k_form_group_vm';
  static const formAdvanced = 'k_form_advanced';
  static const formFieldHost = 'k_form_field_host';
  static const formFieldPort = 'k_form_field_port';
  static const formFieldUsername = 'k_form_field_username';
  static const formFieldPassword = 'k_form_field_password';
  static const formFieldVmid = 'k_form_field_vmid';
  static const formFieldNode = 'k_form_field_node';
  static const formFieldTokenId = 'k_form_field_token_id';
  static const formFieldTokenSecret = 'k_form_field_token_secret';
  static const formSave = 'k_form_save';
  static const formCancel = 'k_form_cancel';

  /// 最近主机卡（MVP 恒定不渲染，TC-072 断言其为 0）
  static const pveHostCard = 'k_pve_host_card';

  // ---- 编辑弹层 ----
  static const sheetHandle = 'k_sheet_handle';
  static const sheetTitle = 'k_sheet_title';
  static const sheetSave = 'k_sheet_save';
  static const sheetCancel = 'k_sheet_cancel';
  static const sheetBody = 'k_sheet_body';

  /// 有未保存改动时的丢弃确认
  static const discard = 'k_discard';

  // ---- 删除确认 ----
  static const deleteSheet = 'k_delete_sheet';
  static const deleteConfirm = 'k_delete_confirm';
  static const deleteCancel = 'k_delete_cancel';

  /// 「同时删除已保存的密码」复选项
  static const deletePurgeCred = 'k_delete_purge_cred';

  // ---- 通用 ----
  static const errorBanner = 'k_error_banner';
  static const emptyState = 'k_empty_state';
  static const toast = 'k_toast';
  static const dock = 'k_dock';
  static const dockPrimary = 'k_dock_primary';
  static const dockSecondary = 'k_dock_secondary';

  /// 单行复制按钮：`k_copy_<field>`
  static String copyKey(String field) => 'k_copy_$field';

  // ---- 设计系统组件（test/design_system 用；不进业务页面）----
  static const dsConnectionRow = 'k_ds_connection_row';
  static const dsConnGo = 'k_ds_conn_go';
  static const dsDock = 'k_ds_dock';
  static const dsEmptyState = 'k_ds_empty_state';
  static const dsInfoPanel = 'k_ds_info_panel';
  static const dsTicketMeter = 'k_ds_ticket_meter';
  static const dsSheet = 'k_ds_sheet';
  static const dsSheetGrabber = 'k_ds_sheet_grabber';
  static const dsConfirmDialog = 'k_ds_confirm_dialog';
  static const dsCopyButton = 'k_ds_copy_button';

  /// 信息面板单行：`k_ds_info_row_<label>`
  static String dsInfoRow(String label) => 'k_ds_info_row_$label';

  /// 单条 PveError 文案：`k_err_<code>`（8 类映射，PR5 生效）
  static String errorKey(String code) => 'k_err_$code';
}