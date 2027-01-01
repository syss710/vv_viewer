/// TC-057 ~ TC-062：归一化与校验的**纯逻辑**用例。
///
/// 这 6 条刻意不挂 widget：`normalizePveForm` / `planSubmit` 是纯函数，
/// 一条用例几毫秒。把它们塞进 widget 用例会有两个后果——跑得慢，且失败原因
/// 混在「渲染错了」与「规则错了」之间分不开。
///
/// 断言里出现的错误文案**全部来自 `vv_strings.dart` 的 `k_err_*` 常量**
/// （A7）：字符串只在一处定义，测试与实现不可能各写一份而悄悄漂移。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:vv_viewer/core/strings/vv_strings.dart';
import 'package:vv_viewer/features/pve_direct/pve_direct_controller.dart';

/// 一份「除被测字段外都合法」的基线，避免每条用例都被别的必填项淹掉。
PveFormValues valid({String host = 'pve.example.lan'}) => PveFormValues(
  host: host,
  port: '8006',
  username: 'root@pam',
  password: 'Sup3rSecret!pw',
  node: 'pve-01',
  vmid: '107',
);

void main() {
  group('TC-057 归一化：scheme / 路径 / 端口拆分', () {
    test("normalizePveForm('https://192.168.1.10:8006/a/b ') → host + 端口 8006", () {
      final v = normalizePveForm(valid(host: 'https://192.168.1.10:8006/a/b '));
      expect(v.host, '192.168.1.10', reason: '去 scheme、截路径、去端口、trim');
      expect(v.port, '8006', reason: '`:port` 必须拆回端口框（02-ux §4.2）');
    });

    test('路径截断发生在拆端口之前：h:8006/a/b 不会得到 8006/a/b', () {
      final v = normalizePveForm(valid(host: 'h:8006/a/b'));
      expect(v.host, 'h');
      expect(v.port, '8006');
    });
  });

  group('TC-058 三种前缀 + 尾斜杠等价', () {
    test('http:// / https:// / spice:// 与尾斜杠归一化结果一致', () {
      final a = normalizePveForm(valid(host: 'http://pve.example.lan/')).host;
      final b = normalizePveForm(valid(host: 'https://pve.example.lan///')).host;
      final c = normalizePveForm(valid(host: 'spice://pve.example.lan')).host;
      final d = normalizePveForm(valid(host: 'PVE.Example.LAN')).host;
      expect(a, 'pve.example.lan');
      expect(b, 'pve.example.lan');
      expect(c, 'pve.example.lan');
      expect(d, 'pve.example.lan', reason: '大小写不同不该产生第二条记录');
      expect({a, b, c, d}.length, 1);
    });

    test('https:// 前缀不残留在任何字段里', () {
      final v = normalizePveForm(valid(host: 'https://pve.example.lan'));
      expect(v.host.contains('https'), isFalse);
    });
  });

  group('TC-059 端口表：0 / 65535 / 65536 / -1 / 80a / 空', () {
    test('0 / 65536 / -1 / 80a → k_err_port_range', () {
      for (final bad in ['0', '65536', '-1', '80a']) {
        final plan = planSubmit(valid().copyWith(port: bad));
        expect(plan.ok, isFalse, reason: '端口「$bad」必须被拦');
        expect(plan.errors['port'], kErrPortRange, reason: '端口「$bad」');
      }
    });

    test('65535 通过', () {
      final plan = planSubmit(valid().copyWith(port: '65535'));
      expect(plan.errors, isEmpty);
    });

    test('空端口落默认 8006（值回写），但仍报 k_err_need_port（TC-060）', () {
      final plan = planSubmit(valid().copyWith(port: ''));
      expect(plan.values.port, '8006', reason: 'TC-059：空 → 落默认 8006 并回写');
      expect(
        plan.errors['port'],
        kErrNeedPort,
        reason: '回写了默认值不等于校验放行：TC-060 要求两个都空时报 need_port',
      );
      expect(
        plan.errors['port'],
        isNot(kErrPortRange),
        reason: '空不是「超范围」，两者不能混成同一条错误',
      );
    });

    test('parsePort 的三态（empty / invalid / ok）', () {
      expect(parsePort(''), PortParse.empty);
      expect(parsePort('0'), PortParse.invalid);
      expect(parsePort('1'), PortParse.ok);
      expect(parsePort('65535'), PortParse.ok);
      expect(parsePort('65536'), PortParse.invalid);
    });
  });

  group('TC-060 port 与 tlsPort 均空 → k_err_need_port', () {
    test('两个都空 → k_err_need_port，提交被拦（widget 侧再验没进 loading）', () {
      final plan = planSubmit(valid().copyWith(port: '', tlsPort: ''));
      expect(plan.ok, isFalse);
      expect(plan.errors['port'], kErrNeedPort);
    });

    test('只填 tlsPort 也算通过（至少填一个）', () {
      final errors = validatePveForm(valid().copyWith(port: '', tlsPort: '61000'));
      expect(errors, isEmpty);
    });
  });

  group('TC-061 密码空 → 提交被拦', () {
    test('密码空时 plan 不通过，且错误落在 password', () {
      final plan = planSubmit(valid().copyWith(password: ''));
      expect(plan.ok, isFalse);
      expect(plan.errors['password'], kErrPasswordRequired);
    });
  });

  group('TC-062 vmid 0 / 空 / 1', () {
    test('0 与空 → k_err_vmid；1 通过', () {
      expect(planSubmit(valid().copyWith(vmid: '0')).errors['vmid'], kErrVmid);
      expect(planSubmit(valid().copyWith(vmid: '')).errors['vmid'], kErrVmid);
      expect(planSubmit(valid().copyWith(vmid: '1')).errors, isEmpty);
    });
  });
}