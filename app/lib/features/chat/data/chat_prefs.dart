import 'package:shared_preferences/shared_preferences.dart';

/// 대화에서 '나'로 고른 이름들 — 다음에 같은 이름이 나오면 묻지 않는다. 이 기기에만 둔다.
class ChatPrefs {
  const ChatPrefs();

  static const myNamesKey = 'chat.myNames';

  Future<Set<String>> myNames() async =>
      ((await SharedPreferences.getInstance()).getStringList(myNamesKey) ??
              const [])
          .toSet();

  Future<void> rememberMe(String name) async {
    final prefs = await SharedPreferences.getInstance();
    final names = {...?prefs.getStringList(myNamesKey), name}.toList();
    // 닉네임은 몇 개면 충분하다 — 오래된 것부터 버린다.
    await prefs.setStringList(
      myNamesKey,
      names.length > 8 ? names.sublist(names.length - 8) : names,
    );
  }
}
