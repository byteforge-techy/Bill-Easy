import 'package:flutter/material.dart';

class OtpScreen extends StatelessWidget {
  final String mobile;
  const OtpScreen({super.key, required this.mobile});
  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: Text('OTP - $mobile')));
}