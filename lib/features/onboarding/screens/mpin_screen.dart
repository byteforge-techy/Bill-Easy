import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MpinScreen extends StatefulWidget {
  final bool isSetup;
  const MpinScreen({super.key, this.isSetup = false});

  @override
  State<MpinScreen> createState() => _MpinScreenState();
}

class _MpinScreenState extends State<MpinScreen> {
  String _pin = '';
  String _confirmPin = '';
  bool _isConfirming = false;
  bool _error = false;
  String _errorMsg = '';

  void _onKey(String key) {
    if (_error) setState(() => _error = false);

    if (key == 'back') {
      setState(() {
        if (_isConfirming) {
          if (_confirmPin.isNotEmpty) {
            _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
          } else {
            _isConfirming = false;
            _confirmPin = '';
          }
        } else {
          if (_pin.isNotEmpty) {
            _pin = _pin.substring(0, _pin.length - 1);
          }
        }
      });
      return;
    }

    setState(() {
      if (_isConfirming) {
        if (_confirmPin.length < 4) {
          _confirmPin += key;
          if (_confirmPin.length == 4) {
            Future.delayed(const Duration(milliseconds: 100), _verifyConfirm);
          }
        }
      } else {
        if (_pin.length < 4) {
          _pin += key;
          if (_pin.length == 4) {
            if (widget.isSetup) {
              Future.delayed(const Duration(milliseconds: 150), () {
                if (mounted) setState(() => _isConfirming = true);
              });
            } else {
              Future.delayed(const Duration(milliseconds: 100), _verifyLogin);
            }
          }
        }
      }
    });
  }

  Future<void> _verifyLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final savedPin = prefs.getString('mpin') ?? '';
    if (_pin == savedPin) {
      if (!mounted) return;
      context.go('/');
    } else {
      if (!mounted) return;
      setState(() {
        _error = true;
        _errorMsg = 'Wrong MPIN. Try again!';
        _pin = '';
      });
    }
  }

  Future<void> _verifyConfirm() async {
    if (_pin == _confirmPin) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('mpin', _pin);
      if (!mounted) return;
      context.go('/');
    } else {
      if (!mounted) return;
      setState(() {
        _error = true;
        _errorMsg = 'PINs do not match. Try again!';
        _confirmPin = '';
        _isConfirming = false;
        _pin = '';
      });
    }
  }

  Future<void> _forgotPin() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Forgot MPIN?'),
        content: const Text(
            'Your MPIN will be reset. You will need to set a new one. All your shop data stays safe.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF185FA5)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset MPIN',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('mpin');
      if (!mounted) return;
      // Navigate to MPIN setup — not shop setup
      context.go('/mpin-setup');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  String get _title {
    if (widget.isSetup) {
      return _isConfirming ? 'Confirm your MPIN' : 'Set your MPIN';
    }
    return 'Enter MPIN';
  }

  String get _subtitle {
    if (widget.isSetup) {
      return _isConfirming
          ? 'Enter the same 4-digit PIN again'
          : 'Create a 4-digit PIN to secure your app';
    }
    return 'Enter your 4-digit PIN to continue';
  }

  String get _currentPin => _isConfirming ? _confirmPin : _pin;

  @override
  Widget build(BuildContext context) {
    // Use WillPopScope to prevent back button bypass
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Colors.white,
        // No AppBar — prevents navigation bypass
        body: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 40),

              // Logo
              Container(
                width: 70, height: 70,
                decoration: BoxDecoration(
                  color: const Color(0xFF185FA5),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.receipt_long,
                    color: Colors.white, size: 36),
              ),
              const SizedBox(height: 20),

              Text(_title,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Text(_subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Colors.grey[600])),
              ),
              const SizedBox(height: 40),

              // PIN dots
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (i) {
                  final filled = i < _currentPin.length;
                  final isActive = i == _currentPin.length;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    width: 20, height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled
                          ? const Color(0xFF185FA5)
                          : Colors.transparent,
                      border: Border.all(
                        color: _error
                            ? Colors.red
                            : isActive
                            ? const Color(0xFF185FA5)
                            : Colors.grey.shade300,
                        width: 2,
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),

              // Error message
              AnimatedOpacity(
                opacity: _error ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAECE7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(_errorMsg,
                      style: const TextStyle(
                          color: Color(0xFFA32D2D), fontSize: 13)),
                ),
              ),
              const SizedBox(height: 8),

              // Step indicator for setup
              if (widget.isSetup)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _stepDot(active: !_isConfirming, done: _isConfirming),
                    const SizedBox(width: 8),
                    _stepDot(active: _isConfirming, done: false),
                  ],
                ),

              const Spacer(),

              // Number pad
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Column(
                  children: [
                    _keyRow(['1', '2', '3']),
                    const SizedBox(height: 12),
                    _keyRow(['4', '5', '6']),
                    const SizedBox(height: 12),
                    _keyRow(['7', '8', '9']),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        SizedBox(
                          width: 72, height: 72,
                          child: !widget.isSetup
                              ? TextButton(
                            onPressed: _forgotPin,
                            child: const Text('Forgot?',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF185FA5))),
                          )
                              : const SizedBox(),
                        ),
                        _keyButton('0'),
                        SizedBox(
                          width: 72, height: 72,
                          child: IconButton(
                            onPressed: () => _onKey('back'),
                            icon: const Icon(Icons.backspace_outlined,
                                color: Color(0xFF185FA5), size: 24),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _keyRow(List<String> keys) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: keys.map(_keyButton).toList(),
    );
  }

  Widget _keyButton(String key) {
    return GestureDetector(
      onTap: () => _onKey(key),
      child: Container(
        width: 72, height: 72,
        decoration: const BoxDecoration(
          color: Color(0xFFF5F5F5),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Text(key,
              style: const TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w500)),
        ),
      ),
    );
  }

  Widget _stepDot({required bool active, required bool done}) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: active ? 20 : 8,
      height: 8,
      decoration: BoxDecoration(
        color: active || done
            ? const Color(0xFF185FA5)
            : Colors.grey.shade300,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}