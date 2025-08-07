import 'dart:convert';
import 'dart:io';
import 'package:doanngon/View/page/TicketScreen.dart';
import 'package:doanngon/View/page/homepage.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';

// Import GlobalKey từ main.dart (giả sử đã khai báo trong main.dart)
import '../main.dart' show scaffoldMessengerKey; // Thay '../main.dart' bằng đường dẫn thực tế đến main.dart

class PushNotificationService {
  static Future<void> sendFCMNotification(List<String> fcmToken, BuildContext context, List<Map<String, String>> bookingData) async {
    const String projectId = 'nhom5thu4ca1';
    const String fcmUrl = 'https://fcm.googleapis.com/v1/projects/$projectId/messages:send';
    const String serviceAccountPath = 'assets/nhom5thu4ca1-c2bdab81ecac.json';

    try {
      print('Bắt đầu gửi thông báo FCM với token: $fcmToken');
      final serviceAccountJson = await DefaultAssetBundle.of(context).loadString(serviceAccountPath);
      print('Đã tải tệp JSON từ assets: $serviceAccountPath');
      final serviceAccountCredentials = ServiceAccountCredentials.fromJson(serviceAccountJson);

      const scopes = ['https://www.googleapis.com/auth/firebase.messaging'];
      final client = await clientViaServiceAccount(serviceAccountCredentials, scopes);
      print('Đã xác thực client với Firebase');

      try {
        final accessToken = client.credentials.accessToken.data;
        print('Access token: $accessToken');

        // Chuyển đổi bookingData thành chuỗi JSON để gửi
        final bookingDataJson = jsonEncode(bookingData);

        for (String token in fcmToken) {
          final response = await http.post(
            Uri.parse(fcmUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({
              'message': {
                'token': token,
                'notification': {
                  'title': 'Đặt tour thành công!',
                  'body': 'Cảm ơn bạn đã đặt tour với chúng tôi.',
                },
                'data': {
                  'click_action': 'FLUTTER_NOTIFICATION_CLICK',
                  'id': '1',
                  'status': 'done',
                  'bookingData': bookingDataJson, // Thêm dữ liệu booking
                  'screen': 'TicketScreen', // Chỉ định màn hình đích
                },
                'android': {
                  'notification': {
                    'sound': 'default',
                    'channel_id': 'your_channel_id',
                  },
                },
                'apns': {
                  'payload': {
                    'aps': {
                      'sound': 'default',
                    },
                  },
                },
              },
            }),
          );

          if (response.statusCode == 200) {
            print('Đã gửi thông báo FCM v1 thành công cho token $token! Response: ${response.body}');
            
          } else {
            print('Gửi thông báo FCM v1 thất bại cho token $token: ${response.statusCode} - ${response.body}');
            throw Exception('FCM request failed for token $token: ${response.statusCode}');
          }
        }
      } finally {
        client.close();
        print('Đã đóng HTTP client');
      }
    } catch (e) {
      print('Gửi thông báo FCM v1 thất bại: $e');
      rethrow;
    }
  }
}

abstract class BookingEvent {}

class AddPersonEvent extends BookingEvent {}

class RemovePersonEvent extends BookingEvent {}

class SubmitBookingEvent extends BookingEvent {
  final BuildContext context;
  final int tourId;
  final int nguoiDungId;
  final String tourName;
  SubmitBookingEvent(this.context, this.tourId, this.nguoiDungId, this.tourName);
}

class NavigateToTicketScreenEvent extends BookingEvent {
  final BuildContext context;
  NavigateToTicketScreenEvent(this.context);
}

class BookingState {
  final List<Map<String, TextEditingController>> listPerson;
  final List<List<Map<String, String>>> bookings;
  final bool isSubmit;
  final String? error;

  BookingState({
    required this.listPerson,
    required this.bookings,
    required this.isSubmit,
    this.error,
  });
}

class BookingBloc extends Bloc<BookingEvent, BookingState> {
  BookingBloc()
      : super(BookingState(
          listPerson: [
            {"name": TextEditingController(), "phone": TextEditingController()}
          ],
          bookings: [],
          isSubmit: false,
          error: null,
        )) {
    on<AddPersonEvent>((event, emit) {
      final newList = List<Map<String, TextEditingController>>.from(state.listPerson);
      newList.add({"name": TextEditingController(), "phone": TextEditingController()});
      emit(BookingState(
        listPerson: newList,
        bookings: state.bookings,
        isSubmit: false,
        error: null,
      ));
    });

    on<RemovePersonEvent>((event, emit) {
      if (state.listPerson.length > 1) {
        final newList = List<Map<String, TextEditingController>>.from(state.listPerson);
        final removedPerson = newList.removeLast();
        removedPerson["name"]?.dispose();
        removedPerson["phone"]?.dispose();
        emit(BookingState(
          listPerson: newList,
          bookings: state.bookings,
          isSubmit: false,
          error: null,
        ));
      }
    });

  on<SubmitBookingEvent>((event, emit) async {
  bool allFilled = true;
  String? newError;

  // Kiểm tra thông tin người dùng
  for (var person in state.listPerson) {
    if (person["name"]!.text.trim().isEmpty || person["phone"]!.text.trim().isEmpty) {
      allFilled = false;
      newError = "Vui lòng nhập đầy đủ thông tin";
      break;
    }
  }

  if (allFilled) {
    final newBooking = state.listPerson
        .map((p) => {
              "name": p["name"]!.text.trim(),
              "phone": p["phone"]!.text.trim(),
              "tourName": "Tên tour mẫu"
            })
        .toList();
    final newBookings = List<List<Map<String, String>>>.from(state.bookings)..add(newBooking);

    // Lưu context để sử dụng trước khi điều hướng
    final BuildContext context = event.context;

    // Ẩn bàn phím trước khi thực hiện các tác vụ bất đồng bộ
    FocusScope.of(context).unfocus();

    // 🔔 Gửi thông báo FCM
    try {
      await Firebase.initializeApp(); // Đảm bảo Firebase được khởi tạo
      List<String> token = [
        
        'fMtv84phQBuIB0kmQYANZ-:APA91bGhiXvAMNQD1cUKqn6wNbvZ1Z-3n-74g0p_6-gKeDMBlM0oor9TTsZowU7XkDAn-ot4KtI23x5NCXvgKDGi3721evyefZafklGMEWGIJHGFvi8LI7M',
        'fFBkN-rWTB-M9QPHClhb5u:APA91bERUOyN3RvytIVrkmTHr3nCKJqkaTjrW1A2vJ_733MAiRBPtvV_i9kA4_pBVN816cHjls1duVtzHjcCd5BNIixD7RJTVY2UEQBnyBlucrff4Bt2B6Y'
      ];
      print('FCM Token: $token');
      if (token.isNotEmpty) {
        await PushNotificationService.sendFCMNotification(token, context, newBooking);
        print('Gửi thông báo FCM thành công');
      } else {
        newError = "Không thể lấy FCM token";
      }
    } catch (e) {
      print("Lỗi gửi FCM: $e");
      newError = "Không thể gửi thông báo FCM: $e";
    }

    // 📧 Gửi email
    try {
      final smtpServer = gmail('vantu156123@gmail.com', 'tech bldq yfkf wdem');
      final message = Message()
        ..from = Address('vantu156123@gmail.com', 'bookingtour')
        ..recipients.addAll(['vantu156123@gmail.com', 'nhokdragon4a@gmail.com'])
        ..subject = 'Thông tin đặt tour'
        ..text = 'Thông tin đặt tour:\n${newBooking.map((p) => "Tên: ${p["name"]}, SĐT: ${p["phone"]}").join("\n")}';

      await send(message, smtpServer);
      print('Email đã được gửi thành công');
    } catch (e) {
      print("Gửi email thất bại: $e");
      newError = newError == null ? "Không thể gửi email" : "$newError; Không thể gửi email";
    }

    // ✅ Hiển thị thông báo
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(newError == null ? "Đặt tour thành công!" : "Đặt tour thành công, nhưng có lỗi: $newError"),
      ),
    );

    // Cập nhật trạng thái
    emit(BookingState(
      listPerson: [
        {"name": TextEditingController(), "phone": TextEditingController()}
      ],
      bookings: newBookings,
      isSubmit: true,
      error: newError,
    ));

    // Điều hướng sau khi hoàn tất
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => FullAppPage(bookings: newBookings),
      ),
      (route) => false,
    );
  } else {
    emit(BookingState(
      listPerson: state.listPerson,
      bookings: state.bookings,
      isSubmit: false,
      error: newError,
    ));
  }
});
    on<NavigateToTicketScreenEvent>((event, emit) {
      Navigator.push(
        event.context,
        MaterialPageRoute(
          builder: (context) => TicketScreen(bookings: state.bookings),
        ),
      );
    });
  }

  @override
  Future<void> close() {
    for (var person in state.listPerson) {
      person["name"]?.dispose();
      person["phone"]?.dispose();
    }
    return super.close();
  }
}