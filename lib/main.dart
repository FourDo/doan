import 'package:doanngon/Bloc/bookingnow_bloc.dart';
import 'package:doanngon/Bloc/login_bloc.dart';
import 'package:doanngon/View/page/homepage.dart';
import 'package:doanngon/View/page/loginpage.dart';
import 'package:doanngon/View/page/welcomepage.dart';
import 'package:doanngon/View/page/TicketScreen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:doanngon/Bloc/signup_bloc.dart';
import 'package:doanngon/Bloc/home_bloc.dart';
import 'package:doanngon/Bloc/favorite_bloc.dart';
import 'package:doanngon/View/page/FavoriteScreen.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' as localNotifications; // Thêm alias
import 'package:flutter/scheduler.dart';
import 'dart:convert';

// Cấu hình flutter_local_notifications
final localNotifications.FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    localNotifications.FlutterLocalNotificationsPlugin();

Future<void> setupFlutterLocalNotifications() async {
  const localNotifications.AndroidInitializationSettings initializationSettingsAndroid =
      localNotifications.AndroidInitializationSettings('@mipmap/ic_launcher');

  const localNotifications.InitializationSettings initializationSettings =
      localNotifications.InitializationSettings(android: initializationSettingsAndroid);

  // Cấu hình callback cho sự kiện nhấn thông báo
  await flutterLocalNotificationsPlugin.initialize(
    initializationSettings,
    onDidReceiveNotificationResponse: (localNotifications.NotificationResponse response) {
      print('Nhấn vào thông báo từ flutter_local_notifications: ${response.payload}');
      // Xử lý điều hướng nếu cần
      if (response.payload != null) {
        try {
          final data = jsonDecode(response.payload!);
          _handleNotificationNavigation(data);
        } catch (e) {
          print('Lỗi giải mã payload từ flutter_local_notifications: $e');
        }
      }
    },
  );
}
Future<void> showNotification(RemoteMessage message) async {
  final localNotifications.AndroidNotificationDetails androidNotificationDetails =
      localNotifications.AndroidNotificationDetails(
    'your_channel_id',
    'your_channel_name',
    channelDescription: 'your_channel_description',
    importance: localNotifications.Importance.max,
    priority: localNotifications.Priority.high,
    showWhen: true,
  );

  final localNotifications.NotificationDetails notificationDetails =
      localNotifications.NotificationDetails(android: androidNotificationDetails);

  // Kiểm tra và mã hóa message.data
  String? payload;
  if (message.data.isNotEmpty) {
    try {
      payload = jsonEncode(message.data);
      print('Notification payload: $payload');
    } catch (e) {
      print('Lỗi mã hóa message.data: $e');
      payload = null;
    }
  } else {
    print('message.data rỗng');
  }

  await flutterLocalNotificationsPlugin.show(
    0,
    message.notification?.title,
    message.notification?.body,
    notificationDetails,
    payload: payload, // Chỉ truyền payload nếu hợp lệ
  );
}

// Hàm xử lý thông báo trong background
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  print('Received background message: ${message.notification?.title} - ${message.notification?.body}');
}

// GlobalKey để truy cập ScaffoldMessengerState
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Cấu hình flutter_local_notifications
  await setupFlutterLocalNotifications();

  // Đăng ký handler cho thông báo background
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  runApp(const MyApp());
}
void _handleNotificationNavigation(Map<String, dynamic> data) {
    print('Notification data: $data');
    final screen = data['screen'];

    if (screen == 'TicketScreen') {
      final bookingDataJson = data['bookingData'];
      if (bookingDataJson != null) {
        try {
          final List<dynamic> bookingData = jsonDecode(bookingDataJson);
          final bookings = [
            bookingData.map((item) => Map<String, String>.from(item)).toList()
          ];

          SchedulerBinding.instance.addPostFrameCallback((_) {
            navigatorKey.currentState?.push(
              MaterialPageRoute(
                builder: (context) => TicketScreen(bookings: bookings),
              ),
            );
          });
        } catch (e) {
          print('Lỗi giải mã bookingData: $e');
          scaffoldMessengerKey.currentState?.showSnackBar(
            SnackBar(content: Text('Lỗi hiển thị thông tin booking')),
          );
        }
      } else {
        print('Không tìm thấy dữ liệu bookingData');
        scaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(content: Text('Không tìm thấy thông tin booking')),
        );
      }
    } else if (screen == 'favorites') {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        navigatorKey.currentState?.pushNamed('/favorites');
      });
    } else {
      print('Màn hình không xác định: $screen');
    }
  }


class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  _MyAppState createState() => _MyAppState();
}

void printFCMToken() async {
  String? token = await FirebaseMessaging.instance.getToken();
  print("FCM Token: $token");
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    printFCMToken();
    _setupFirebaseMessaging();
  }

  void _setupFirebaseMessaging() async {
    FirebaseMessaging messaging = FirebaseMessaging.instance;


    // Lắng nghe thông báo khi ứng dụng ở foreground
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    print('Received foreground message: ${message.notification?.title} - ${message.notification?.body}');
    if (message.notification != null) {
      showNotification(message);
      scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            '${message.notification?.title}: ${message.notification?.body}',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    }
  });

  // Xử lý khi nhấn vào thông báo (ứng dụng ở background hoặc foreground)
  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    print('Nhấn vào thông báo (onMessageOpenedApp): ${message.data}');
    _handleNotificationNavigation(message.data);
  });

  // Xử lý thông báo khi ứng dụng được mở từ trạng thái terminated
  messaging.getInitialMessage().then((RemoteMessage? message) {
    if (message != null) {
      print('App opened from terminated state (getInitialMessage): ${message.data}');
      _handleNotificationNavigation(message.data);
    } else {
      print('No initial message found');
    }
  });
  }

  
  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (context) => SignupBloc()),
        BlocProvider(create: (context) => LoginBloc()),
        BlocProvider(create: (context) => HomeBloc()),
        BlocProvider(create: (context) => BookingBloc()),
        BlocProvider(create: (context) => FavoriteBloc()),
      ],
      child: MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        title: 'Flutter Demo',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
          useMaterial3: true,
        ),
        home: const Welcomepage(),
        routes: {
          '/favorites': (context) => const FavoriteScreen(),
        },
      ),
    );
  }
}