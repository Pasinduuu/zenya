import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/yezor_router.dart';
import '../../../../core/theme/yezor_theme.dart';
import '../../data/auth_service.dart';
import '../../data/registration_options.dart';
import '../../services/document_name_verifier.dart';
import '../../services/native_document_scanner.dart';
import 'verification/live_face_check_screen.dart';
import 'package:country_picker/country_picker.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _authService = AuthService();
  final _picker = ImagePicker();
  final _documentNameVerifier = const DocumentNameVerifier();
  final _nativeDocumentScanner = const NativeDocumentScanner();

  final _accountKey = GlobalKey<FormState>();
  final _personalKey = GlobalKey<FormState>();
  final _preferencesKey = GlobalKey<FormState>();
  final _detailsKey = GlobalKey<FormState>();

  int _step = 0;
  bool _isLoading = false;
  bool _socialAuthLoading = false;
  bool _hidePassword = true;
  bool _hideConfirmPassword = true;
  bool _usingSocialAuth = false;
  bool _documentOcrLoading = false;
  bool _documentNameMatched = false;
  bool _documentDobMatched = false;
  bool _documentVerificationPassed = false;

  String _documentOcrText = '';
  String _documentVerificationMessage = '';

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _firstNameController = TextEditingController();
  final _middleNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cityController = TextEditingController();
  final _bioController = TextEditingController();
  final _limitsController = TextEditingController();

  DateTime? _dob;
  int? _age;

  String _gender = '';
  String _relationshipStatus = '';
  String _country = 'Sri Lanka';
  String _religion = '';
  String _education = '';
  String _height = '';
  String _weight = '';
  String _beard = '';
  String _zodiac = '';
  String _documentType = '';

  final List<String> _sexuality = [];
  final List<String> _lookingFor = [];
  final List<String> _desires = [];
  final List<String> _interests = [];
  final List<String> _bdsmRoles = [];
  final List<String> _languages = [];

  final List<File> _profilePhotos = [];
  int _mainPhotoIndex = 0;

  File? _documentFront;
  File? _documentBack;
  File? _selfieWithDocument;
  File? _liveFaceCheck;

  bool _livenessPassed = false;
  List<String> _livenessChallenges = <String>[];

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _firstNameController.dispose();
    _middleNameController.dispose();
    _lastNameController.dispose();
    _displayNameController.dispose();
    _phoneController.dispose();
    _cityController.dispose();
    _bioController.dispose();
    _limitsController.dispose();
    super.dispose();
  }

  String get _fullName {
    return [
      _firstNameController.text.trim(),
      _middleNameController.text.trim(),
      _lastNameController.text.trim(),
    ].where((part) => part.isNotEmpty).join(' ');
  }

  DateTime _dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }

  DateTime _latestEligibleDob() {
    final today = _dateOnly(DateTime.now());
    final eligibleYear = today.year - 18;

    final maximumDay = DateUtils.getDaysInMonth(eligibleYear, today.month);

    return DateTime(eligibleYear, today.month, today.day.clamp(1, maximumDay));
  }

  int _calculateAge(DateTime dob) {
    final today = _dateOnly(DateTime.now());
    final birthday = _dateOnly(dob);

    var age = today.year - birthday.year;

    final birthdayOccurredThisYear =
        today.month > birthday.month ||
        (today.month == birthday.month && today.day >= birthday.day);

    if (!birthdayOccurredThisYear) {
      age--;
    }

    return age;
  }

  bool _isEligibleDob(DateTime? dob) {
    if (dob == null) return false;

    final selectedDob = _dateOnly(dob);
    final latestAllowedDob = _latestEligibleDob();

    return !selectedDob.isAfter(latestAllowedDob) &&
        _calculateAge(selectedDob) >= 18;
  }

  String _formatDob(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  Future<void> _continueWithGoogle() async {
    if (_socialAuthLoading || _isLoading) return;

    setState(() {
      _socialAuthLoading = true;
    });

    try {
      final credential = await _authService.signUpWithGoogle();
      final user = credential.user;

      if (user == null) {
        throw FirebaseAuthException(
          code: 'google-user-not-found',
          message: 'Google account could not be loaded.',
        );
      }

      final email = user.email?.trim() ?? '';
      final displayName = user.displayName?.trim() ?? '';

      if (email.isNotEmpty) {
        _emailController.text = email;
      }

      if (displayName.isNotEmpty) {
        final parts = displayName
            .split(RegExp(r'\s+'))
            .where((part) => part.trim().isNotEmpty)
            .toList();

        if (parts.isNotEmpty && _firstNameController.text.trim().isEmpty) {
          _firstNameController.text = parts.first;
        }

        if (parts.length > 1 && _lastNameController.text.trim().isEmpty) {
          _lastNameController.text = parts.sublist(1).join(' ');
        }

        if (_displayNameController.text.trim().isEmpty) {
          _displayNameController.text = displayName;
        }
      }

      if (!mounted) return;

      setState(() {
        _usingSocialAuth = true;
        _step = 1;
      });
    } on FirebaseAuthException catch (error) {
      _showError(error.message ?? 'Google signup failed. Please try again.');
    } catch (error) {
      _showError('Google signup failed. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _socialAuthLoading = false;
        });
      }
    }
  }

  Future<void> _continueWithApple() async {
    if (_socialAuthLoading || _isLoading) return;

    setState(() {
      _socialAuthLoading = true;
    });

    try {
      final credential = await _authService.signUpWithApple();
      final user = credential.user;

      if (user == null) {
        throw FirebaseAuthException(
          code: 'apple-user-not-found',
          message: 'Apple account could not be loaded.',
        );
      }

      final email = user.email?.trim() ?? '';
      final displayName = user.displayName?.trim() ?? '';

      if (email.isNotEmpty) {
        _emailController.text = email;
      }

      if (displayName.isNotEmpty) {
        final parts = displayName
            .split(RegExp(r'\s+'))
            .where((part) => part.trim().isNotEmpty)
            .toList();

        if (parts.isNotEmpty && _firstNameController.text.trim().isEmpty) {
          _firstNameController.text = parts.first;
        }

        if (parts.length > 1 && _lastNameController.text.trim().isEmpty) {
          _lastNameController.text = parts.sublist(1).join(' ');
        }

        if (_displayNameController.text.trim().isEmpty) {
          _displayNameController.text = displayName;
        }
      }

      if (!mounted) return;

      setState(() {
        _usingSocialAuth = true;
        _step = 1;
      });
    } on FirebaseAuthException catch (error) {
      _showError(error.message ?? 'Apple signup failed. Please try again.');
    } catch (error) {
      _showError('Apple signup failed. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _socialAuthLoading = false;
        });
      }
    }
  }

  Future<void> _showAgeRestrictionWarning(String message) async {
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          icon: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: YezorColors.danger.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.no_accounts_rounded,
              color: YezorColors.danger,
              size: 32,
            ),
          ),
          title: const Text('Age restriction', textAlign: TextAlign.center),
          content: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: YezorColors.textSecondary,
              fontSize: 15,
              height: 1.45,
              fontWeight: FontWeight.w600,
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
              child: const Text('Select another date'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _pickDob() async {
    final latestAllowedDob = _latestEligibleDob();

    DateTime initialDate = _dob == null ? latestAllowedDob : _dateOnly(_dob!);

    if (initialDate.isAfter(latestAllowedDob)) {
      initialDate = latestAllowedDob;
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(1900, 1, 1),
      lastDate: latestAllowedDob,
      currentDate: DateTime.now(),
      initialDatePickerMode: DatePickerMode.year,
      initialEntryMode: DatePickerEntryMode.calendar,
      helpText: 'Select your date of birth',
      fieldLabelText: 'Date of birth',
      errorInvalidText: 'You must be at least 18 years old.',
      cancelText: 'Cancel',
      confirmText: 'Confirm',
    );

    if (picked == null || !mounted) return;

    final selectedDob = _dateOnly(picked);
    final selectedAge = _calculateAge(selectedDob);

    if (!_isEligibleDob(selectedDob) || selectedAge < 18) {
      setState(() {
        _dob = null;
        _age = null;
      });

      await _showAgeRestrictionWarning(
        'You must be at least 18 years old to create a Yezor account.',
      );

      return;
    }

    setState(() {
      _dob = selectedDob;
      _age = selectedAge;
    });
  }

  Future<void> _pickProfilePhoto() async {
    if (_profilePhotos.length >= 6) {
      _showError('You can upload maximum 6 profile photos.');
      return;
    }

    final image = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
    );

    if (image == null) return;

    setState(() {
      _profilePhotos.add(File(image.path));
      if (_profilePhotos.length == 1) _mainPhotoIndex = 0;
    });
  }

  bool get _requiresDocumentBack {
    return _documentType == 'Driver Licence' ||
        _documentType == 'Driver License' ||
        _documentType == 'National ID';
  }

  void _resetDocumentVerification() {
    _documentNameMatched = false;
    _documentDobMatched = false;
    _documentVerificationPassed = false;
    _documentOcrText = '';
    _documentVerificationMessage = '';
  }

  Future<void> _scanIdentityDocument() async {
    if (_documentOcrLoading) return;

    if (_documentType.isEmpty) {
      _showError('Select a document type first.');
      return;
    }

    try {
      final pages = await _nativeDocumentScanner.scan();

      if (pages.isEmpty || !mounted) return;

      setState(() {
        _documentFront = pages.first;
        _documentBack = pages.length > 1 ? pages[1] : null;

        _resetDocumentVerification();
      });

      await _verifyDocumentFront(pages.first);

      if (_requiresDocumentBack && pages.length < 2 && mounted) {
        _showError('Scan both the front and back of your $_documentType.');
      }
    } on PlatformException catch (error) {
      _showError(error.message ?? 'The document scanner could not be opened.');
    } catch (error) {
      _showError('Document scanning failed: $error');
    }
  }

  Future<void> _startLiveFaceCheck() async {
    final result = await Navigator.of(context).push<LiveFaceCheckResult>(
      MaterialPageRoute<LiveFaceCheckResult>(
        fullscreenDialog: true,
        builder: (_) => const LiveFaceCheckScreen(),
      ),
    );

    if (!mounted || result == null || !result.passed) return;

    setState(() {
      _liveFaceCheck = File(result.imagePath);
      _livenessPassed = true;
      _livenessChallenges = List<String>.from(result.completedChallenges);
    });

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Live face verification completed successfully.'),
        ),
      );
  }

  Future<void> _pickVerificationImage(String type) async {
    if (_documentOcrLoading) return;

    final isFrontCamera = type == 'selfieWithDocument' || type == 'liveFace';

    final image = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 92,
      maxWidth: 2400,
      preferredCameraDevice: isFrontCamera
          ? CameraDevice.front
          : CameraDevice.rear,
    );

    if (image == null || !mounted) return;

    final file = File(image.path);

    setState(() {
      if (type == 'front') {
        _documentFront = file;
        _resetDocumentVerification();
      } else if (type == 'back') {
        _documentBack = file;
      } else if (type == 'selfieWithDocument') {
        _selfieWithDocument = file;
      } else if (type == 'liveFace') {
        _liveFaceCheck = file;
      }
    });

    if (type == 'front') {
      await _verifyDocumentFront(file);
    }
  }

  Future<void> _verifyDocumentFront(File file) async {
    final firstName = _firstNameController.text.trim();
    final middleName = _middleNameController.text.trim();
    final lastName = _lastNameController.text.trim();

    if (firstName.isEmpty || lastName.isEmpty) {
      _showError(
        'Your first and last names must be entered before document verification.',
      );
      return;
    }

    if (_dob == null) {
      _showError('Select your date of birth before document verification.');
      return;
    }

    setState(() {
      _documentOcrLoading = true;
      _documentVerificationPassed = false;
      _documentVerificationMessage =
          'Scanning your document and checking your identity details...';
    });

    final result = await _documentNameVerifier.verify(
      image: file,
      firstName: firstName,
      middleName: middleName,
      lastName: lastName,
      dateOfBirth: _dob!,
    );

    if (!mounted) return;

    setState(() {
      _documentOcrLoading = false;
      _documentNameMatched = result.nameMatched;
      _documentDobMatched = result.dateOfBirthMatched;
      _documentVerificationPassed = result.passed;
      _documentOcrText = result.extractedText;
      _documentVerificationMessage = result.message;
    });

    if (!result.passed) {
      _showError(result.message);
    }
  }

  void _removeProfilePhoto(int index) {
    setState(() {
      _profilePhotos.removeAt(index);

      if (_profilePhotos.isEmpty) {
        _mainPhotoIndex = 0;
      } else if (_mainPhotoIndex >= _profilePhotos.length) {
        _mainPhotoIndex = 0;
      }
    });
  }

  void _toggleListItem(List<String> list, String value) {
    setState(() {
      if (list.contains(value)) {
        list.remove(value);
      } else {
        list.add(value);
      }
    });
  }

  void _nextStep() {
    if (_isLoading) return;

    if (_step == 0) {
      final valid = _accountKey.currentState?.validate() ?? false;

      if (!valid) return;
    }

    if (_step == 1) {
      if (!_validatePersonalStep()) {
        return;
      }

      // Final defensive check before leaving Step 2.
      if (_dob == null || !_isEligibleDob(_dob) || _calculateAge(_dob!) < 18) {
        setState(() {
          _dob = null;
          _age = null;
        });

        _showAgeRestrictionWarning(
          'You cannot continue because you are under 18 years old.',
        );

        return;
      }
    }

    if (_step == 2 && !_validatePreferenceStep()) {
      return;
    }

    if (_step == 3) {
      final valid = _detailsKey.currentState?.validate() ?? false;

      if (!valid) return;
    }

    if (_step == 4 && !_validatePhotosStep()) {
      return;
    }

    if (_step == 5 && !_validateVerificationStep()) {
      return;
    }

    if (_step == 5) {
      _submitRegistration();
      return;
    }

    setState(() {
      _step++;
    });
  }

  void _previousStep() {
    if (_step == 0) {
      Navigator.of(context).pop();
      return;
    }

    setState(() => _step--);
  }

  bool _validatePersonalStep() {
    final formValid = _personalKey.currentState?.validate() ?? false;

    if (!formValid) {
      return false;
    }

    if (_dob == null) {
      _showAgeRestrictionWarning('Please select your date of birth.');
      return false;
    }

    final verifiedAge = _calculateAge(_dob!);

    if (!_isEligibleDob(_dob) || verifiedAge < 18) {
      setState(() {
        _dob = null;
        _age = null;
      });

      _showAgeRestrictionWarning(
        'You must be at least 18 years old to continue. Please select another date of birth.',
      );

      return false;
    }

    _age = verifiedAge;

    if (_gender.isEmpty) {
      _showError('Gender is required.');
      return false;
    }

    return true;
  }

  bool _validatePreferenceStep() {
    if (!_preferencesKey.currentState!.validate()) return false;

    if (_lookingFor.isEmpty) {
      _showError('Select at least one Looking For option.');
      return false;
    }

    return true;
  }

  bool _validatePhotosStep() {
    if (_profilePhotos.isEmpty) {
      _showError('At least one profile photo is required.');
      return false;
    }

    if (_mainPhotoIndex >= _profilePhotos.length) {
      _showError('Please select a main profile photo.');
      return false;
    }

    return true;
  }

  bool _validateVerificationStep() {
    if (_documentType.isEmpty) {
      _showError('Please select document type.');
      return false;
    }

    if (_documentFront == null) {
      _showError('Please scan the front side of your document.');
      return false;
    }

    if (_documentOcrLoading) {
      _showError('Please wait while your document is being checked.');
      return false;
    }

    if (!_documentVerificationPassed ||
        !_documentNameMatched ||
        !_documentDobMatched) {
      _showError(
        _documentVerificationMessage.isEmpty
            ? 'Your document name and date of birth must match your registration details.'
            : _documentVerificationMessage,
      );
      return false;
    }

    if (_requiresDocumentBack && _documentBack == null) {
      _showError('Please scan the back side of your $_documentType.');
      return false;
    }

    if (_selfieWithDocument == null) {
      _showError('Please take a selfie holding your document.');
      return false;
    }

    if (_liveFaceCheck == null || !_livenessPassed) {
      _showError('Complete all live face movements before continuing.');
      return false;
    }

    return true;
  }

  Future<void> _submitRegistration() async {
    final finalAge = _dob == null ? null : _calculateAge(_dob!);

    if (_dob == null ||
        finalAge == null ||
        finalAge < 18 ||
        !_isEligibleDob(_dob)) {
      if (mounted) {
        setState(() {
          _dob = null;
          _age = null;
          _step = 1;
        });
      }

      await _showAgeRestrictionWarning(
        'Registration has been stopped because you must be at least 18 years old.',
      );

      return;
    }

    _age = finalAge;

    if (!_isEligibleDob(_dob)) {
      _showError('Registration stopped: you must be at least 18 years old.');

      if (mounted) {
        setState(() => _step = 1);
      }

      return;
    }

    if (!_documentVerificationPassed ||
        !_documentNameMatched ||
        !_documentDobMatched) {
      _showError(
        'Registration stopped: the document name and date of birth must match your registration details.',
      );

      if (mounted) {
        setState(() => _step = 5);
      }

      return;
    }

    _age = _calculateAge(_dob!);

    setState(() => _isLoading = true);

    try {
      final profileData = {
        'displayName': _displayNameController.text.trim(),
        'firstName': _firstNameController.text.trim(),
        'middleName': _middleNameController.text.trim(),
        'lastName': _lastNameController.text.trim(),
        'fullName': _fullName,
        'phone': _phoneController.text.trim(),
        'dob': _dob?.toIso8601String(),
        'age': _age,
        'gender': _gender,
        'sexuality': _sexuality,
        'orientation': _sexuality,
        'relationshipStatus': _relationshipStatus,
        'relationshipType': _relationshipStatus,
        'lookingFor': _lookingFor,
        'desires': _desires,
        'interests': _interests,
        'languages': _languages,
        'religion': _religion,
        'education': _education,
        'city': _cityController.text.trim(),
        'country': _country,
        'location': {'city': _cityController.text.trim(), 'country': _country},
        'bio': _bioController.text.trim(),
        'about': _bioController.text.trim(),
        'limits': _limitsController.text.trim(),
        'roles': _bdsmRoles,
        'bdsmRoles': _bdsmRoles,
        'height': _height,
        'weight': _weight,
        'beard': _beard,
        'zodiac': _zodiac,
        'documentType': _documentType,
        'documentNameMatched': _documentNameMatched,
        'documentDobMatched': _documentDobMatched,
        'documentVerificationPassed': _documentVerificationPassed,
        'documentOcrCompleted': _documentOcrText.isNotEmpty,
        'verificationStatus': 'pending_admin_review',
        'verificationMethod': 'mlkit_name_and_liveness_challenge',
        'livenessPassed': _livenessPassed,
        'livenessChallenges': _livenessChallenges,
        'verificationName': {
          'firstName': _firstNameController.text.trim(),
          'middleName': _middleNameController.text.trim(),
          'lastName': _lastNameController.text.trim(),
          'fullName': _fullName,
        },
      };

      await _authService.registerFullProfile(
        email: _emailController.text,
        password: _passwordController.text,
        profileData: profileData,
        profilePhotos: _profilePhotos,
        mainPhotoIndex: _mainPhotoIndex,
        documentFront: _documentFront!,
        documentBack: _documentBack,
        selfieWithDocument: _selfieWithDocument!,
        liveFaceCheck: _liveFaceCheck!,
        useCurrentAuthenticatedUser: _usingSocialAuth,
      );

      if (!mounted) return;

      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(YezorRoutes.root, (_) => false);
    } on FirebaseAuthException catch (error) {
      _showError(error.message ?? 'Registration failed.');
    } catch (_) {
      _showError('Registration failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _stepTitle() {
    switch (_step) {
      case 0:
        return 'Account';
      case 1:
        return 'Personal';
      case 2:
        return 'Preferences';
      case 3:
        return 'Details';
      case 4:
        return 'Photos';
      case 5:
        return 'Verification';
      default:
        return 'Register';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YezorColors.background,
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: YezorColors.backgroundGradient,
        ),
        child: SafeArea(
          child: Column(
            children: [
              _Header(title: _stepTitle(), step: _step, onBack: _previousStep),
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          final offset = Tween<Offset>(
                            begin: const Offset(0.035, 0),
                            end: Offset.zero,
                          ).animate(animation);

                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: offset,
                              child: child,
                            ),
                          );
                        },
                        child: _RegisterStepCard(
                          key: ValueKey<int>(_step),
                          child: _buildStep(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _RegisterBottomAction(
                loading: _isLoading,
                isLastStep: _step == 5,
                onPressed: _nextStep,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case 0:
        return _accountStep();
      case 1:
        return _personalStep();
      case 2:
        return _preferencesStep();
      case 3:
        return _detailsStep();
      case 4:
        return _photosStep();
      case 5:
        return _verificationStep();
      default:
        return _accountStep();
    }
  }

  Widget _accountStep() {
    return Form(
      key: _accountKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _StepHeading(
            title: 'Create your account',
            subtitle: 'Join Yezor and start making meaningful connections.',
          ),
          _SocialSignupButton(
            label: 'Continue with Google',
            icon: const _GoogleMark(),
            loading: _socialAuthLoading,
            onTap: _continueWithGoogle,
          ),
          const SizedBox(height: 12),
          _SocialSignupButton(
            label: 'Continue with Apple',
            icon: const Icon(
              Icons.apple_rounded,
              color: YezorColors.text,
              size: 25,
            ),
            loading: _socialAuthLoading,
            onTap: _continueWithApple,
          ),
          const SizedBox(height: 24),
          const _AuthDivider(),
          const SizedBox(height: 24),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Email address',
              hintText: 'Enter your email',
              prefixIcon: Icon(Icons.email_outlined),
            ),
            validator: (value) {
              final email = value?.trim() ?? '';
              final emailRegex = RegExp(r'^[^@]+@[^@]+\.[^@]+$');

              if (email.isEmpty) return 'Email is required';
              if (!emailRegex.hasMatch(email)) {
                return 'Enter a valid email';
              }

              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _passwordController,
            obscureText: _hidePassword,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Password',
              hintText: 'Create a secure password',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    _hidePassword = !_hidePassword;
                  });
                },
                icon: Icon(
                  _hidePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
            validator: (value) {
              if (_usingSocialAuth) return null;

              final password = value ?? '';

              if (password.isEmpty) return 'Password is required';

              if (password.length < 8) {
                return 'Password must be at least 8 characters';
              }

              if (!RegExp(r'[A-Z]').hasMatch(password)) {
                return 'Add at least one uppercase letter';
              }

              if (!RegExp(r'[0-9]').hasMatch(password)) {
                return 'Add at least one number';
              }

              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: _hideConfirmPassword,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Confirm password',
              hintText: 'Enter your password again',
              prefixIcon: const Icon(Icons.lock_reset_rounded),
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    _hideConfirmPassword = !_hideConfirmPassword;
                  });
                },
                icon: Icon(
                  _hideConfirmPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
            validator: (value) {
              if (_usingSocialAuth) return null;

              if (value == null || value.isEmpty) {
                return 'Password confirmation is required';
              }

              if (value != _passwordController.text) {
                return 'Passwords do not match';
              }

              return null;
            },
          ),
          const SizedBox(height: 14),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.shield_outlined, color: YezorColors.primary, size: 17),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Your account and verification details are kept private and protected.',
                  style: TextStyle(
                    color: YezorColors.textMuted,
                    fontSize: 11.5,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _personalStep() {
    return Form(
      key: _personalKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepHeading(
            title: 'Name and personal info',
            subtitle: 'These details help create a trusted Yezor profile.',
          ),
          TextFormField(
            controller: _firstNameController,
            decoration: const InputDecoration(labelText: 'First name'),
            onChanged: (_) => setState(() {}),
            validator: (value) {
              if ((value ?? '').trim().isEmpty) {
                return 'First name is required';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _middleNameController,
            decoration: const InputDecoration(labelText: 'Middle name'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _lastNameController,
            decoration: const InputDecoration(labelText: 'Last name'),
            onChanged: (_) => setState(() {}),
            validator: (value) {
              if ((value ?? '').trim().isEmpty) {
                return 'Last name is required';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          Text(
            'Full name: ${_fullName.isEmpty ? 'Auto generated' : _fullName}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _displayNameController,
            decoration: const InputDecoration(labelText: 'Display name'),
            validator: (value) {
              if ((value ?? '').trim().isEmpty) {
                return 'Display name is required';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          _PickerCard(
            title: 'Date of birth',
            value: _dob == null ? 'Select DOB' : _formatDob(_dob!),
            icon: Icons.calendar_month_rounded,
            onTap: _pickDob,
          ),
          if (_age != null) ...[
            const SizedBox(height: 10),
            Text('Age: $_age', style: Theme.of(context).textTheme.bodyMedium),
          ],
          const SizedBox(height: 16),
          TextFormField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Phone number'),
          ),
          const SizedBox(height: 16),
          _DropdownField(
            title: 'Gender',
            value: _gender,
            options: RegistrationOptions.gender,
            onChanged: (value) => setState(() => _gender = value),
          ),
          const SizedBox(height: 16),
          _MultiSelectSection(
            title: 'Sexual orientation',
            options: RegistrationOptions.sexualOrientation,
            selected: _sexuality,
            onTap: (value) => _toggleListItem(_sexuality, value),
          ),
          const SizedBox(height: 16),
          _DropdownField(
            title: 'Relationship status',
            value: _relationshipStatus,
            options: RegistrationOptions.relationshipStatus,
            onChanged: (value) => setState(() => _relationshipStatus = value),
          ),
        ],
      ),
    );
  }

  Widget _preferencesStep() {
    return Form(
      key: _preferencesKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepHeading(
            title: 'Dating preferences',
            subtitle: 'Choose what you are looking for on Yezor.',
          ),
          _MultiSelectSection(
            title: 'Looking for',
            options: RegistrationOptions.lookingFor,
            selected: _lookingFor,
            onTap: (value) => _toggleListItem(_lookingFor, value),
          ),
          const SizedBox(height: 20),
          _MultiSelectSection(
            title: 'Desires',
            options: RegistrationOptions.desires,
            selected: _desires,
            onTap: (value) => _toggleListItem(_desires, value),
          ),
          const SizedBox(height: 20),
          _MultiSelectSection(
            title: 'BDSM roles',
            options: RegistrationOptions.desires,
            selected: _bdsmRoles,
            onTap: (value) => _toggleListItem(_bdsmRoles, value),
          ),
          const SizedBox(height: 20),
          _MultiSelectSection(
            title: 'Interests',
            options: RegistrationOptions.interests,
            selected: _interests,
            onTap: (value) => _toggleListItem(_interests, value),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _limitsController,
            minLines: 3,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Limits',
              hintText: 'Share your boundaries clearly',
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _bioController,
            minLines: 4,
            maxLines: 7,
            decoration: const InputDecoration(
              labelText: 'Bio / About',
              hintText: 'Tell people about yourself',
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailsStep() {
    return Form(
      key: _detailsKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StepHeading(
            title: 'Location and details',
            subtitle: 'Sri Lanka first, then global users.',
          ),
          _CountryPickerField(
            value: _country,
            onChanged: (value) {
              setState(() => _country = value);
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _cityController,
            decoration: const InputDecoration(labelText: 'City'),
            validator: (value) {
              if ((value ?? '').trim().isEmpty) return 'City is required';
              return null;
            },
          ),
          const SizedBox(height: 20),
          _MultiSelectSection(
            title: 'Languages',
            options: RegistrationOptions.languages,
            selected: _languages,
            onTap: (value) => _toggleListItem(_languages, value),
          ),
          const SizedBox(height: 16),
          _DropdownField(
            title: 'Religion',
            value: _religion,
            options: RegistrationOptions.religion,
            onChanged: (value) => setState(() => _religion = value),
          ),
          const SizedBox(height: 16),
          _DropdownField(
            title: 'Education',
            value: _education,
            options: RegistrationOptions.education,
            onChanged: (value) => setState(() => _education = value),
          ),
          const SizedBox(height: 16),
          _DropdownField(
            title: 'Height',
            value: _height,
            options: RegistrationOptions.height,
            onChanged: (value) => setState(() => _height = value),
          ),
          const SizedBox(height: 16),
          _DropdownField(
            title: 'Weight',
            value: _weight,
            options: RegistrationOptions.weight,
            onChanged: (value) => setState(() => _weight = value),
          ),
          const SizedBox(height: 16),
          _DropdownField(
            title: 'Beard',
            value: _beard,
            options: RegistrationOptions.beard,
            onChanged: (value) => setState(() => _beard = value),
          ),
          const SizedBox(height: 16),
          _DropdownField(
            title: 'Zodiac',
            value: _zodiac,
            options: RegistrationOptions.zodiac,
            onChanged: (value) => setState(() => _zodiac = value),
          ),
        ],
      ),
    );
  }

  Widget _photosStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _StepHeading(
          title: 'Profile photos',
          subtitle: 'Upload up to 6 photos and choose your main photo.',
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ...List.generate(_profilePhotos.length, (index) {
              final isMain = index == _mainPhotoIndex;

              return GestureDetector(
                onTap: () => setState(() => _mainPhotoIndex = index),
                child: Stack(
                  children: [
                    Container(
                      width: 104,
                      height: 136,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isMain
                              ? YezorColors.primary
                              : YezorColors.border,
                          width: isMain ? 2 : 1,
                        ),
                        image: DecorationImage(
                          image: FileImage(_profilePhotos[index]),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isMain
                              ? YezorColors.primary
                              : Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          isMain ? 'Main' : 'Set main',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: GestureDetector(
                        onTap: () => _removeProfilePhoto(index),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: const BoxDecoration(
                            color: Colors.black87,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close_rounded, size: 16),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
            if (_profilePhotos.length < 6)
              GestureDetector(
                onTap: _pickProfilePhoto,
                child: Container(
                  width: 104,
                  height: 136,
                  decoration: BoxDecoration(
                    color: YezorColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: YezorColors.border),
                  ),
                  child: const Icon(
                    Icons.add_photo_alternate_outlined,
                    color: YezorColors.primary,
                    size: 34,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _verificationStep() {
    final needsBack =
        _documentType == 'National ID' || _documentType == 'Driver Licence';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _StepHeading(
          title: 'ID verification',
          subtitle:
              'Select your document, scan it with your camera, take a selfie holding the document, then complete a live face check.',
        ),
        if (_documentOcrLoading || _documentVerificationMessage.isNotEmpty) ...[
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 18),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _documentNameMatched
                  ? const Color(0xFFEAF8EF)
                  : YezorColors.surfaceSoft,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _documentNameMatched
                    ? const Color(0xFF39A866)
                    : YezorColors.border,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_documentOcrLoading)
                  const SizedBox(
                    width: 23,
                    height: 23,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: YezorColors.primary,
                    ),
                  )
                else
                  Icon(
                    _documentNameMatched
                        ? Icons.verified_rounded
                        : Icons.warning_amber_rounded,
                    color: _documentNameMatched
                        ? const Color(0xFF25864B)
                        : YezorColors.primary,
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _documentVerificationMessage,
                    style: TextStyle(
                      color: _documentNameMatched
                          ? const Color(0xFF185F35)
                          : YezorColors.textSecondary,
                      fontSize: 14,
                      height: 1.4,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        _DropdownField(
          title: 'Document type',
          value: _documentType,
          options: RegistrationOptions.documentTypes,
          onChanged: (value) {
            setState(() {
              _documentType = value;
              _documentFront = null;
              _documentBack = null;
              _selfieWithDocument = null;
              _liveFaceCheck = null;
              _resetDocumentVerification();
            });
          },
        ),
        const SizedBox(height: 16),
        if (_documentType.isNotEmpty) ...[
          _UploadCard(
            title: 'Scan and verify document front',
            subtitle: 'Keep the document flat and readable',
            file: _documentFront,
            onTap: _scanIdentityDocument,
          ),
          const SizedBox(height: 16),
          if (needsBack)
            _UploadCard(
              title: 'Scan document back',
              subtitle: 'Keep the document flat and readable',
              file: _documentBack,
              onTap: () => _pickVerificationImage('back'),
            ),
          if (needsBack) const SizedBox(height: 16),
          _UploadCard(
            title: 'Selfie holding document',
            subtitle: 'Hold the selected document beside your face',
            file: _selfieWithDocument,
            onTap: () => _pickVerificationImage('selfieWithDocument'),
          ),
          const SizedBox(height: 16),
          _UploadCard(
            title: 'Live face check',
            subtitle: 'Take a fresh face photo with the front camera',
            file: _liveFaceCheck,
            onTap: _startLiveFaceCheck,
          ),
        ],
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: YezorColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: YezorColors.border),
          ),
          child: Text(
            'Verification name: ${_fullName.isEmpty ? 'Not completed' : _fullName}\n'
            'Status after submit: pending\n'
            'Your document name must match your registration name. Final approval is completed by Yezor.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}

class _RegisterStepCard extends StatelessWidget {
  const _RegisterStepCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 24),
      decoration: BoxDecoration(
        color: YezorColors.surface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: YezorColors.border),
        boxShadow: [
          BoxShadow(
            color: YezorColors.text.withValues(alpha: 0.045),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _RegisterBottomAction extends StatelessWidget {
  const _RegisterBottomAction({
    required this.loading,
    required this.isLastStep,
    required this.onPressed,
  });

  final bool loading;
  final bool isLastStep;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      decoration: BoxDecoration(
        color: YezorColors.background.withValues(alpha: 0.96),
        border: const Border(top: BorderSide(color: YezorColors.border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SizedBox(
            width: double.infinity,
            height: 58,
            child: FilledButton(
              onPressed: loading ? null : onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: YezorColors.primary,
                disabledBackgroundColor: YezorColors.primary.withValues(
                  alpha: 0.38,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(19),
                ),
              ),
              child: loading
                  ? const SizedBox(
                      width: 23,
                      height: 23,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          isLastStep ? 'Complete registration' : 'Continue',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          isLastStep
                              ? Icons.check_rounded
                              : Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.step,
    required this.onBack,
  });

  final String title;
  final int step;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final progress = (step + 1) / 6;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              Row(
                children: [
                  Material(
                    color: YezorColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      onTap: onBack,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: YezorColors.border),
                        ),
                        child: const Icon(
                          Icons.arrow_back_rounded,
                          color: YezorColors.text,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: YezorColors.text,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.45,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Step ${step + 1} of 6',
                          style: const TextStyle(
                            color: YezorColors.textMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    height: 38,
                    constraints: const BoxConstraints(minWidth: 58),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: YezorColors.primary.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      '${((progress * 100).round())}%',
                      style: const TextStyle(
                        color: YezorColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: YezorColors.border,
                  color: YezorColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SocialSignupButton extends StatelessWidget {
  const _SocialSignupButton({
    required this.label,
    required this.icon,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final Widget icon;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: YezorColors.surfaceElevated,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        onTap: loading ? null : onTap,
        borderRadius: BorderRadius.circular(19),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: loading ? 0.55 : 1,
          child: Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: YezorColors.borderStrong),
            ),
            child: Row(
              children: [
                SizedBox(width: 30, child: Center(child: icon)),
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: YezorColors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.1,
                    ),
                  ),
                ),
                SizedBox(
                  width: 30,
                  child: loading
                      ? const Center(
                          child: SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: YezorColors.primary,
                            ),
                          ),
                        )
                      : const Icon(
                          Icons.arrow_forward_rounded,
                          color: YezorColors.textMuted,
                          size: 18,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: YezorColors.surfaceElevated,
        shape: BoxShape.circle,
        border: Border.all(color: YezorColors.border),
      ),
      child: const Text(
        'G',
        style: TextStyle(
          color: YezorColors.primary,
          fontSize: 15,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _AuthDivider extends StatelessWidget {
  const _AuthDivider();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: Divider(color: YezorColors.border, height: 1)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'OR CONTINUE WITH EMAIL',
            style: TextStyle(
              color: YezorColors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
        ),
        Expanded(child: Divider(color: YezorColors.border, height: 1)),
      ],
    );
  }
}

class _StepHeading extends StatelessWidget {
  const _StepHeading({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              gradient: YezorColors.primaryGradient,
              borderRadius: BorderRadius.circular(100),
            ),
          ),
          const SizedBox(height: 17),
          Text(
            title,
            style: const TextStyle(
              color: YezorColors.text,
              fontSize: 28,
              height: 1.04,
              fontWeight: FontWeight.w900,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            subtitle,
            style: const TextStyle(
              color: YezorColors.textMuted,
              fontSize: 13.5,
              height: 1.45,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CountryPickerField extends StatelessWidget {
  const _CountryPickerField({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: value,
      validator: (_) {
        if (value.trim().isEmpty) {
          return 'Country is required';
        }

        return null;
      },
      builder: (field) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Material(
              color: YezorColors.surfaceElevated,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  showCountryPicker(
                    context: context,
                    showPhoneCode: false,
                    showSearch: true,
                    searchAutofocus: true,
                    showDragHandle: true,
                    moveAlongWithKeyboard: true,
                    favorite: const <String>['LK', 'AU'],
                    countryListTheme: CountryListThemeData(
                      backgroundColor: YezorColors.background,
                      textStyle: const TextStyle(
                        color: YezorColors.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                      bottomSheetHeight:
                          MediaQuery.sizeOf(context).height * 0.78,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                      inputDecoration: InputDecoration(
                        labelText: 'Search countries',
                        hintText: 'Type a country name',
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        fillColor: YezorColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: const BorderSide(
                            color: YezorColors.border,
                          ),
                        ),
                      ),
                    ),
                    onSelect: (country) {
                      onChanged(country.name);
                      field.didChange(country.name);
                    },
                  );
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 66),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: field.hasError
                          ? YezorColors.danger
                          : YezorColors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: const BoxDecoration(
                          color: YezorColors.surfaceSoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.public_rounded,
                          color: YezorColors.primary,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Country',
                              style: TextStyle(
                                color: YezorColors.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              value.isEmpty ? 'Select country' : value,
                              style: const TextStyle(
                                color: YezorColors.text,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: YezorColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (field.hasError) ...[
              const SizedBox(height: 7),
              Padding(
                padding: const EdgeInsets.only(left: 13),
                child: Text(
                  field.errorText!,
                  style: const TextStyle(
                    color: YezorColors.danger,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _DropdownField extends StatelessWidget {
  const _DropdownField({
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value.isEmpty ? null : value,
      decoration: InputDecoration(labelText: title),
      dropdownColor: YezorColors.surfaceElevated,
      items: options
          .map(
            (option) =>
                DropdownMenuItem<String>(value: option, child: Text(option)),
          )
          .toList(),
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
      validator: (selected) {
        if (title == 'Country' && (selected == null || selected.isEmpty)) {
          return 'Country is required';
        }
        return null;
      },
    );
  }
}

class _MultiSelectSection extends StatelessWidget {
  const _MultiSelectSection({
    required this.title,
    required this.options,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final List<String> options;
  final List<String> selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.map((option) {
            final isSelected = selected.contains(option);

            return GestureDetector(
              onTap: () => onTap(option),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? YezorColors.primary : YezorColors.surface,
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(
                    color: isSelected
                        ? YezorColors.primary
                        : YezorColors.border,
                  ),
                ),
                child: Text(
                  option,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : YezorColors.textSecondary,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _PickerCard extends StatelessWidget {
  const _PickerCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: YezorColors.surfaceElevated,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          constraints: const BoxConstraints(minHeight: 66),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: YezorColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: YezorColors.primary.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: YezorColors.primary, size: 21),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: YezorColors.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      value,
                      style: const TextStyle(
                        color: YezorColors.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: YezorColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UploadCard extends StatelessWidget {
  const _UploadCard({
    required this.title,
    required this.subtitle,
    required this.file,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final File? file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final selected = file != null;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 160,
        width: double.infinity,
        decoration: BoxDecoration(
          color: YezorColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? YezorColors.primary : YezorColors.border,
          ),
          image: selected
              ? DecorationImage(image: FileImage(file!), fit: BoxFit.cover)
              : null,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: selected ? Colors.black.withValues(alpha: 0.42) : null,
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.all(18),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.camera_alt_rounded,
                  color: selected ? YezorColors.secondary : YezorColors.primary,
                  size: 32,
                ),
                const SizedBox(height: 10),
                Text(
                  selected ? '$title selected' : title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: YezorColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  selected ? 'Tap to retake' : subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: YezorColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
