import 'package:flutter/widgets.dart';

/// Quan sát viên route dùng chung của app.
///
/// Trang nào giữ **bản chụp** dữ liệu thì cần biết lúc route đè lên nó đóng lại
/// (`didPopNext`): kho bị ghi liên tục trong lúc bị che — player ghi tiến độ
/// mỗi 5 giây — mà nạp lại ngay từng nhịp là dựng lại cả danh sách cho một màn
/// không ai nhìn thấy. Hoãn tới đúng lúc người dùng thấy lại là vừa.
///
/// Tham số kiểu để `dynamic` chứ không `void`: `ModalRoute.of<T>` lọc bằng
/// `route is ModalRoute<T>`, mà generic của Dart là invariant — route thật là
/// `MaterialPageRoute<Object?>` nên hỏi theo `<void>` sẽ trả về `null`.
final RouteObserver<ModalRoute<dynamic>> appRouteObserver =
    RouteObserver<ModalRoute<dynamic>>();
