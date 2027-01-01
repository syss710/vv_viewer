/// 组件与页面 key 常量。
///
/// **为什么集中一处**：G4 要求 `find.text` 归零、G5 要求 `find.byKey` 单调不降。
/// 测试必须靠稳定 key 定位而不是文案（文案会改、要国际化），所以 key 字符串一旦
/// 被测试引用就是契约，散落在各处会漂移。这里用 `k` 前缀与普通变量区分。
///
/// 命名规范：**Dart 常量名用 lowerCamelCase**（满足 `constant_identifier_names`），
/// **字符串值用 `k_<域>_<语义>` 全小写下划线**（与 03-ui-design §6 状态表一致，
/// 且测试里 grep 字符串比 grep 标识符更直观）。
library;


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

  /// 列表骨架屏（TC-112）。首帧列表尚未载入时显示，与 [libraryEmpty]
  /// 互斥——「还在读」和「确实没有」是两种状态，不能共用同一个 key。
  static const librarySkeleton = 'k_lib_skeleton';

  /// 筛选前的总数计数（「共 N 条」）。筛选后另显筛选结果数，
  /// 因此这个 key 恒定表示**未筛选**的总数。
  static const libraryCount = 'k_lib_count';

  /// 有数据但**当前筛选**一条都不匹配时的占位。
  ///
  /// 与 [libraryEmpty] 互斥且语义相反：空库屏无 chips 无 Dock，
  /// 本占位保留两者（02-ux §4.1「筛选为空 Dock 仍在」）。共用 key 会让
  /// TC-074「空态屏没有 Dock」在筛选场景下变成一条无法解释的断言。
  static const libraryFilteredEmpty = 'k_lib_filtered_empty';

  /// 单行连接：`k_connection_row_<id>`，由 [connectionRowKey] 生成
  static String connectionRowKey(String id) => 'k_connection_row_$id';

  /// 单行圆形连接钮：`k_connection_go_<id>`
  static String connectionGoKey(String id) => 'k_connection_go_$id';

  /// 单行行尾 ⋮ 菜单钮：`k_row_menu_<id>`
  static String rowMenuKey(String id) => 'k_row_menu_$id';

  /// 单行的高亮容器：`k_row_highlight_<id>`（D8：保存后定位并高亮 1.5s）。
  ///
  /// 只在该行**正在高亮**时才渲染，因此 TC-083 断言它「出现 → 1.6s 后消失」
  /// 就是断言高亮本身的存续，而不是去比对一个颜色值（颜色会被深色主题改掉）。
  static String rowHighlightKey(String id) => 'k_row_highlight_$id';

  /// 列表的 `PageStorageKey`：`lib_<filter>`（03-frontend-plan §5.2）。
  ///
  /// 与 [connectionRowKey] 不同，它是**滚动位置**的契约而非组件定位契约：
  /// 测试用 `Scrollable.of` 取 `ScrollPosition` 断言 offset 保留。
  static String libraryListStorageKey(String filter) => 'lib_$filter';

  // ---- 筛选 chips ----
  static const chipAll = 'k_chip_all';
  static const chipPve = 'k_chip_pve';
  static const chipManual = 'k_chip_manual';

  // ---- 详情页 ----
  static const detailTitle = 'k_detail_title';
  static const detailBadge = 'k_detail_badge';

  /// 详情页返回连接库。系统返回键同样可用，但这个钮是**焦点序列的起点**，
  /// 键盘/读屏用户需要它可被定位（W4.5 的焦点顺序：返回 → 票据卡 → 主按钮）。
  static const btnBack = 'k_btn_back';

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

  /// 「获取票据并连接」——PVE 取票页底部主按钮。
  /// 名字取自 02-ux §6；PR4 新页 `PveDirectPage` 继续复用，不随旧页删除。
  static const btnFetchConnect = 'k_btn_fetch_connect';

  /// 空态「从 PVE 直连」入口（Dock 次要钮，02-ux §6）。
  static const btnPveDirect = 'k_btn_pve_direct';

  /// 空态「打开 .vv 文件」入口（Dock 主钮，02-ux §6 / TC-074）。
  static const btnOpenVv = 'k_btn_open_vv';

  /// 空态「手动新增连接」入口（Dock 第三钮，02-ux §6）。
  static const btnAddManual = 'k_btn_add_manual';

  /// 密码明文/圆点切换（`password` 输入框的行内眼睛钮）。
  ///
  /// 独立 key 而不复用 [formFieldPassword]：测试要断言「点这个钮后文字变了」，
  /// 定位输入框本身拿不到可点的目标。
  static const btnTogglePassword = 'k_btn_toggle_password';

  /// 详情页「复制全部」——把 host/port/票据等一次性复制成可分享文本。
  ///
  /// 与字段级 [copyKey] 区分：那个复制单个字段，这个复制整块信息。
  static const btnCopyAll = 'k_btn_copy_all';

  // ---- 提示行 ----
  static const hintPrefetch = 'k_hint_prefetch';
  static const hintExpiring = 'k_hint_expiring';
  static const hintSessionOpts = 'k_hint_session_opts';

  /// 详情页「.vv 来源」提示行——显示这条记录是从哪个 `.vv` 导入的，
  /// 以及原文已脱敏（不含密码）。
  static const hintVvSource = 'k_hint_vv_source';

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

  /// 表单里的 SPICE 代理地址输入框（从 `.vv` 的 `proxy=` 预填）。
  ///
  /// 与 [formFieldHost] 分开：两者语义不同（API 地址 vs 代理地址），
  /// 测试要分别断言预填值。
  static const formFieldProxy = 'k_form_field_proxy';
  static const formSave = 'k_form_save';
  static const formCancel = 'k_form_cancel';

  /// 最近主机卡（MVP 恒定不渲染，TC-072 断言其为 0）
  static const pveHostCard = 'k_pve_host_card';

  // ---- PVE 取票页（旧页 `screens/pve_spice_screen.dart` 已于 PR4 删除）----
  // 旧页删除后只留下 [btnFetchConnect]（新页 `PveDirectPage` 复用同一个 key，
  // 因为 02-ux §6 的文案与断言口径没变）。其余三个随旧页一并清理。

  // ---- 编辑弹层 ----
  static const sheetHandle = 'k_sheet_handle';
  static const sheetTitle = 'k_sheet_title';
  static const sheetSave = 'k_sheet_save';
  static const sheetCancel = 'k_sheet_cancel';
  static const sheetBody = 'k_sheet_body';

  /// 有未保存改动时的丢弃确认
  static const discard = 'k_discard';

  /// 编辑弹层顶部标题（「新增连接」/「编辑连接」文案所在处）。
  ///
  /// 与 [sheetTitle] 区分：那是弹层的静态标题槽，这个随 `isNew` 变文案，
  /// TC-096 要断言"标题确实换了"，所以必须能独立定位。
  static const sheetTitleEdit = 'k_sheet_title_edit';

  // ---- 行尾 ⋮ 菜单项 ----
  // TC-093 要断言"菜单 3 项、删除在末位"，逐项得有 key；用 `k_menu_*`
  // 而非 `copyKey('edit')`——copyKey 语义是"复制该字段"，菜单项不复制。
  static const menuEdit = 'k_menu_edit';
  static const menuDelete = 'k_menu_delete';
  static const menuCopy = 'k_menu_copy';

  // ---- 删除确认 ----
  static const deleteSheet = 'k_delete_sheet';
  static const deleteConfirm = 'k_delete_confirm';
  static const deleteCancel = 'k_delete_cancel';

  /// 「同时删除已保存的密码」复选项
  static const deletePurgeCred = 'k_delete_purge_cred';

  // ---- 通用 ----
  static const errorBanner = 'k_error_banner';

  /// 迁移未完成时的琥珀**只读**横幅（TC-111）。
  ///
  /// 与 [errorBanner] 分开：错误条是 danger 色、带重试动作、贴在主按钮上方；
  /// 本横幅是 amber 色、**没有动作**（手动重试会与下次冷启的自动迁移打架）、
  /// 固定在页面顶部。两者语义与视觉都不同，不能共用 key。
  static const bannerReadonly = 'k_banner_readonly';
  static const emptyState = 'k_empty_state';

  /// 空态主标题（「还没有连接」一类）。
  ///
  /// 与 [emptyState] 区分：那个是整块空态容器，TC-112 要断言"首帧未就绪时
  /// 标题文案不出现"——容器可能已挂载（例如骨架屏在同一槽位），标题才是
  /// "确实没有数据"的证据。
  static const emptyTitle = 'k_empty_title';

  /// 密码掩码文本（`••••••••`）。TC-091 断言"默认不显明文"必须有可定位对象，
  /// 明文时不渲染这个 key，掩码时渲染——比断言字符内容稳。
  static const passwordMasked = 'k_password_masked';

  static const toast = 'k_toast';

  /// 保存成功的 toast。与 [toast] 区分：TC-084 要求"同屏 toast ≤1"，
  /// 断言要能区分是哪一条 toast，否则计数与语义混在一起。
  static const toastSaved = 'k_toast_saved';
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

  /// 单条 PveError 文案：`k_err_<code>`（8 类映射，PR4 起生效）
  static String errorKey(String code) => 'k_err_$code';

  // ---- PR4：PVE 直连表单（02-ux §4.2）----
  static const pagePveDirect = 'k_page_pve_direct';
  static const formScroll = 'k_form_scroll';
  static const formAdvancedToggle = 'k_form_advanced_toggle';
  static const formFieldTlsPort = 'k_form_field_tls_port';
  static const discardDialog = 'k_discard_dialog';
  static const discardConfirm = 'k_discard_confirm';
  static const discardCancel = 'k_discard_cancel';
  static const formSwitchTls = 'k_form_switch_tls';
  static const formTlsHint = 'k_form_tls_hint';
  static const formPrefillHint = 'k_hint_prefilled_slot';
  static const formErrorBanner = 'k_form_error_banner';

  // ---- PR4：编辑弹层（02-ux §4.4）----
  static const sheetEdit = 'k_sheet_edit';

  /// 顶部右侧「保存」：键盘弹起仍可见且 ≥48dp（A6/TC-100），必须挂在编辑弹层自己的保存钮上。
  static const btnSheetSave = 'k_btn_sheet_save';
  static const btnSheetCancel = 'k_btn_sheet_cancel';
  static const sheetError = 'k_sheet_error';
  static const sheetPveReadonly = 'k_sheet_pve_readonly';
  static const sheetFieldTitle = 'k_sheet_field_title';
  static const hintPveReadonly = 'k_hint_pve_readonly';

  // ---- PR4：删除确认与 aSPICE 降级 ----
  static const toastDeleted = 'k_toast_deleted';
  static const aspiceFallback = 'k_aspice_fallback';
  static const btnAspiceStore = 'k_btn_aspice_store';

  /// 降级块里的「改用外部 aSPICE」（Q2-A）。
  static const btnUseExternalAspice = 'k_btn_use_external_aspice';

  // ---- PR5：设置弹层骨架（02-ux §4.5，MVP 无入口）----
  /// 已保存凭据的**计数**（「已保存 N 组密码」）。
  ///
  /// 与 [credNone] 互斥：0 组时渲染后者。两者共用同一个 key 会让
  /// 「确实有凭据」和「一条都没有」在测试里长得一样。
  static const credCount = 'k_cred_count';

  /// 一组凭据都没有时的占位（不是错误，不给动作）。
  static const credNone = 'k_cred_none';

  /// 外观分段（系统 / 浅色 / 深色）。MVP 只渲染不生效——
  /// 设置弹层本身没有入口，这一段是**骨架占位**。
  static const settingsAppearance = 'k_settings_appearance';

  /// 「数据只存在本机」的存储说明块。
  static const settingsStorage = 'k_settings_storage';
}
