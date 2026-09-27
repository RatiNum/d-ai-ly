import 'package:flutter/material.dart';

/// 탭 화면의 스크롤 목록 하단 여백.
///
/// 앱 셸이 입력바·탭바를 하단 독으로 두고 본문을 그 뒤까지 늘리므로(extendBody),
/// 목록의 마지막 항목이 독에 가리지 않으려면 독 높이만큼 비워야 한다. 그 높이는
/// Scaffold 가 본문의 MediaQuery.padding.bottom 으로 알려 준다. 고정값(120)을 쓰면
/// 독 높이가 바뀔 때(초안 띠·키보드) 마지막 항목이 잘린다.
double listBottomPadding(BuildContext context) =>
    MediaQuery.paddingOf(context).bottom + 16;
