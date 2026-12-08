import 'dart:io';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../core/api/api_client.dart';
import '../core/api/api_service.dart';
import '../core/services/session_manager.dart';
import '../models/education_model.dart';
import '../models/community_model.dart';
import '../models/gotra_model.dart';
import '../models/profession_model.dart';
import '../models/user_model.dart';
import '../views/auth/pending_status_screen.dart';
import '../views/home/vivah_home_screen.dart';
import '../views/register/widgets/square_image_crop_screen.dart';

class RegisterController extends GetxController {
  final ApiService _apiService = ApiService();
  final ImagePicker _imagePicker = ImagePicker();

  // Loading States
  final RxBool isLoadingDropdowns = false.obs;
  final RxBool isLoadingGotra = false.obs;
  final RxBool isSubmitting = false.obs;

  // Step Tracking
  final RxInt currentStep = 0.obs;

  // Dynamic API Dropdown Lists
  final RxList<EducationModel> educationList = <EducationModel>[].obs;
  final RxList<CommunityModel> communityList = <CommunityModel>[].obs;
  final RxList<GotraModel> gotraList = <GotraModel>[].obs;
  final RxList<ProfessionModel> professionList = <ProfessionModel>[].obs;

  // Selected Dropdown Values
  final Rxn<EducationModel> selectedEducation = Rxn<EducationModel>();
  final Rxn<CommunityModel> selectedCommunity = Rxn<CommunityModel>();
  final Rxn<GotraModel> selectedGotra = Rxn<GotraModel>();
  final Rxn<ProfessionModel> selectedProfession = Rxn<ProfessionModel>();
  final RxList<CommunityModel> selectedMarryCommunities = <CommunityModel>[].obs;

  // Basic Personal Info Controllers
  final TextEditingController nameController = TextEditingController();
  final TextEditingController dobController = TextEditingController();
  final TextEditingController tobController = TextEditingController();
  final TextEditingController pobController = TextEditingController();
  final TextEditingController emailController = TextEditingController();

  // Gender
  final RxString selectedGender = 'Male'.obs;

  // Height
  final RxString selectedHeightFeet = '5'.obs;
  final RxString selectedHeightInch = '6'.obs;
  final List<String> feetOptions = ['4', '5', '6', '7'];
  final List<String> inchOptions = List.generate(12, (index) => index.toString());

  // Profession / Occupation Dynamic Fields
  final TextEditingController companyNameController = TextEditingController();
  final TextEditingController companyTypeController = TextEditingController();
  final TextEditingController businessNameController = TextEditingController();
  final TextEditingController businessTypeController = TextEditingController();
  final TextEditingController otherProfessionController = TextEditingController();
  final TextEditingController annualIncomeController = TextEditingController();

  // Family Controllers & Counts
  final TextEditingController fatherNameController = TextEditingController();
  final TextEditingController motherNameController = TextEditingController();
  final RxInt brotherMarried = 0.obs;
  final RxInt brotherUnMarried = 0.obs;
  final RxInt sisterMarried = 0.obs;
  final RxInt sisterUnMarried = 0.obs;

  // Address & Housing
  final TextEditingController userAddressController = TextEditingController();
  final TextEditingController userCurrentCityController = TextEditingController();
  final RxString houseType = 'Own'.obs; // Own / Rent

  // Contact Info
  final TextEditingController contactNameController = TextEditingController();
  final TextEditingController mobileController = TextEditingController();
  final TextEditingController alternateContactNameController = TextEditingController();
  final TextEditingController alternateMobileNoController = TextEditingController();

  // Marital Status & Conditions
  final RxString marriedBefore = 'No'.obs; // Yes / No
  final RxString divorceStatus = 'Divorced'.obs; // Divorced / Awaiting Divorce / Widowed
  final RxString childrenFromPriorMarriage = 'No'.obs; // Yes / No
  final RxInt childrenCount = 1.obs;
  final RxString childrenWith = 'Living with me'.obs; // Living with me / Not living with me

  // Horoscope & Preferences
  final RxString physicalDisability = 'No'.obs; // Yes / No
  final RxString willMarrySameGotra = 'No'.obs; // Yes / No
  final RxString isManglik = 'No'.obs; // Yes / No / Anshik Manglik / Don't Know
  final RxString willMarryManglik = 'Yes'.obs; // Yes / No / Doesn't Matter

  // User Summary / Bio
  final TextEditingController userSummaryController = TextEditingController();

  // Photos
  final Rxn<File> fullImage = Rxn<File>();
  final Rxn<File> faceImage = Rxn<File>();

  RegisterController({String? initialMobile}) {
    if (initialMobile != null && initialMobile.isNotEmpty) {
      mobileController.text = initialMobile;
    }
  }

  @override
  void onInit() {
    super.onInit();
    loadAllDropdownData();
  }

  @override
  void onClose() {
    nameController.dispose();
    dobController.dispose();
    tobController.dispose();
    pobController.dispose();
    emailController.dispose();
    companyNameController.dispose();
    companyTypeController.dispose();
    businessNameController.dispose();
    businessTypeController.dispose();
    otherProfessionController.dispose();
    annualIncomeController.dispose();
    fatherNameController.dispose();
    motherNameController.dispose();
    userAddressController.dispose();
    userCurrentCityController.dispose();
    contactNameController.dispose();
    mobileController.dispose();
    alternateContactNameController.dispose();
    alternateMobileNoController.dispose();
    userSummaryController.dispose();
    super.onClose();
  }

  /// Load Education, Community, and Profession concurrently
  Future<void> loadAllDropdownData() async {
    isLoadingDropdowns.value = true;
    try {
      final results = await Future.wait([
        _apiService.getEducationList(),
        _apiService.getCommunityList(),
        _apiService.getProfessionList(),
      ]);

      educationList.assignAll(results[0] as List<EducationModel>);
      communityList.assignAll(results[1] as List<CommunityModel>);
      professionList.assignAll(results[2] as List<ProfessionModel>);

      // Default select first items if available
      if (educationList.isNotEmpty) {
        selectedEducation.value = educationList.first;
      }
      if (communityList.isNotEmpty) {
        onCommunityChanged(communityList.first);
      }
      if (professionList.isNotEmpty) {
        selectedProfession.value = professionList.first;
      }
    } catch (e) {
      debugPrint("❌ Error loading initial dropdown data: $e");
    } finally {
      isLoadingDropdowns.value = false;
    }
  }

  /// When Community is selected, dynamically fetch its Gotras
  Future<void> onCommunityChanged(CommunityModel? community) async {
    if (community == null) return;
    selectedCommunity.value = community;
    selectedGotra.value = null;
    gotraList.clear();

    isLoadingGotra.value = true;
    try {
      final list = await _apiService.getGotraList(community.id);
      gotraList.assignAll(list);
      if (gotraList.isNotEmpty) {
        selectedGotra.value = gotraList.first;
      }
    } catch (e) {
      debugPrint("❌ Error loading gotra for community ${community.id}: $e");
    } finally {
      isLoadingGotra.value = false;
    }
  }

  /// Date of Birth Picker
  Future<void> pickDateOfBirth(BuildContext context) async {
    final now = DateTime.now();
    final initialDate = DateTime(now.year - 24, now.month, now.day);
    final firstDate = DateTime(now.year - 70);
    final lastDate = DateTime(now.year - 18, now.month, now.day);

    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFFE5097F),
              onPrimary: Colors.white,
              onSurface: Color(0xFF212121),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      dobController.text = DateFormat('yyyy-MM-dd').format(picked);
    }
  }

  /// Time of Birth Picker
  Future<void> pickTimeOfBirth(BuildContext context) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 10, minute: 0),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFFE5097F),
              onPrimary: Colors.white,
              onSurface: Color(0xFF212121),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final hour = picked.hour.toString().padLeft(2, '0');
      final minute = picked.minute.toString().padLeft(2, '0');
      tobController.text = '$hour:$minute';
    }
  }

  /// Show prominent centered popup dialog instead of small bottom snackbar
  void _showCenterPopup({
    required String title,
    required String message,
    bool isError = true,
  }) {
    final Color accent = isError ? const Color(0xFFD32F2F) : const Color(0xFF4CAF50);
    final IconData icon = isError ? Icons.warning_amber_rounded : Icons.check_circle_rounded;

    Get.dialog(
      Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: accent, size: 36),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF475569),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: () => Get.back(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF880E4F),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    'OK, Got It',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      barrierDismissible: true,
    );
  }

  /// Image Pickers with Square Cropping
  Future<void> pickFullImage(ImageSource source) async {
    try {
      final XFile? file = await _imagePicker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 1600,
      );
      if (file != null) {
        final File? cropped = await Get.to<File?>(
          () => SquareImageCropScreen(
            imageFile: File(file.path),
            title: 'Crop Full Photo (Square)',
          ),
        );
        if (cropped != null) {
          fullImage.value = cropped;
        }
      }
    } catch (e) {
      debugPrint("Error picking full image: $e");
    }
  }

  Future<void> cropFullImage() async {
    if (fullImage.value == null) return;
    final File? cropped = await Get.to<File?>(
      () => SquareImageCropScreen(
        imageFile: fullImage.value!,
        title: 'Crop Full Photo (Square)',
      ),
    );
    if (cropped != null) {
      fullImage.value = cropped;
    }
  }

  Future<void> pickFaceImage(ImageSource source) async {
    try {
      final XFile? file = await _imagePicker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 1200,
      );
      if (file != null) {
        final File? cropped = await Get.to<File?>(
          () => SquareImageCropScreen(
            imageFile: File(file.path),
            title: 'Crop Face Photo (Square)',
          ),
        );
        if (cropped != null) {
          faceImage.value = cropped;
        }
      }
    } catch (e) {
      debugPrint("Error picking face image: $e");
    }
  }

  Future<void> cropFaceImage() async {
    if (faceImage.value == null) return;
    final File? cropped = await Get.to<File?>(
      () => SquareImageCropScreen(
        imageFile: faceImage.value!,
        title: 'Crop Face Photo (Square)',
      ),
    );
    if (cropped != null) {
      faceImage.value = cropped;
    }
  }

  /// Toggle Marry In Community multiple selections
  void toggleMarryCommunity(CommunityModel community) {
    if (selectedMarryCommunities.contains(community)) {
      selectedMarryCommunities.remove(community);
    } else {
      selectedMarryCommunities.add(community);
    }
  }

  /// Validates a specific step in the registration flow
  bool validateStep(int step) {
    switch (step) {
      case 0: // Basic Info
        if (nameController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please enter your full name.');
          return false;
        }
        if (dobController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please select your Date of Birth.');
          return false;
        }
        if (tobController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please select your Time of Birth.');
          return false;
        }
        if (pobController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please enter your Place of Birth.');
          return false;
        }
        final email = emailController.text.trim();
        if (email.isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please enter your Email Address.');
          return false;
        }
        if (!GetUtils.isEmail(email)) {
          _showCenterPopup(title: 'Invalid Email', message: 'Please enter a valid Email Address format.');
          return false;
        }
        return true;

      case 1: // Education & Career
        if (selectedEducation.value == null) {
          _showCenterPopup(title: 'Required Field', message: 'Please select your Education.');
          return false;
        }
        if (selectedProfession.value == null) {
          _showCenterPopup(title: 'Required Field', message: 'Please select your Profession.');
          return false;
        }
        final prof = selectedProfession.value!;
        if (prof.isPrivateOrGovt) {
          if (companyNameController.text.trim().isEmpty) {
            _showCenterPopup(title: 'Required Field', message: 'Please enter Company Name.');
            return false;
          }
          if (companyTypeController.text.trim().isEmpty) {
            _showCenterPopup(title: 'Required Field', message: 'Please enter Company Type.');
            return false;
          }
          if (annualIncomeController.text.trim().isEmpty) {
            _showCenterPopup(title: 'Required Field', message: 'Please enter Annual Income.');
            return false;
          }
        } else if (prof.isBusiness) {
          if (businessNameController.text.trim().isEmpty) {
            _showCenterPopup(title: 'Required Field', message: 'Please enter Business Name.');
            return false;
          }
          if (businessTypeController.text.trim().isEmpty) {
            _showCenterPopup(title: 'Required Field', message: 'Please enter Business Type.');
            return false;
          }
          if (annualIncomeController.text.trim().isEmpty) {
            _showCenterPopup(title: 'Required Field', message: 'Please enter Annual Income.');
            return false;
          }
        } else if (prof.isSelfEmployed) {
          if (annualIncomeController.text.trim().isEmpty) {
            _showCenterPopup(title: 'Required Field', message: 'Please enter Annual Income.');
            return false;
          }
        } else if (prof.isOthers) {
          if (otherProfessionController.text.trim().isEmpty) {
            _showCenterPopup(title: 'Required Field', message: 'Please enter Other Profession.');
            return false;
          }
          if (annualIncomeController.text.trim().isEmpty) {
            _showCenterPopup(title: 'Required Field', message: 'Please enter Annual Income.');
            return false;
          }
        }
        return true;

      case 2: // Family Details
        if (fatherNameController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: "Please enter your Father's name.");
          return false;
        }
        if (userAddressController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please enter your Address.');
          return false;
        }
        if (userCurrentCityController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please enter your Current City.');
          return false;
        }
        return true;

      case 3: // Community & Gotra
        if (selectedCommunity.value == null) {
          _showCenterPopup(title: 'Required Field', message: 'Please select your Community.');
          return false;
        }
        if (selectedGotra.value == null) {
          _showCenterPopup(title: 'Required Field', message: 'Please select your Gotra.');
          return false;
        }
        return true;

      case 4: // Contact & Photos
        if (contactNameController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please enter Contact Person Name.');
          return false;
        }
        if (mobileController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please enter Mobile Number.');
          return false;
        }
        if (alternateContactNameController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please enter Alternate Contact Name.');
          return false;
        }
        if (alternateMobileNoController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please enter Alternate Mobile Number.');
          return false;
        }
        if (userSummaryController.text.trim().isEmpty) {
          _showCenterPopup(title: 'Required Field', message: 'Please enter a brief summary about yourself.');
          return false;
        }
        if (fullImage.value == null) {
          _showCenterPopup(title: 'Required Image', message: 'Please upload your Full Length Photo.');
          return false;
        }
        if (faceImage.value == null) {
          _showCenterPopup(title: 'Required Image', message: 'Please upload your Close-up Face Photo.');
          return false;
        }
        return true;

      default:
        return true;
    }
  }

  /// Validates the form data across all steps and submits to API
  Future<void> submitRegistration() async {
    for (int step = 0; step <= 4; step++) {
      if (!validateStep(step)) {
        currentStep.value = step;
        return;
      }
    }

    // Determine conditional company_name, company_type, annual_income
    String companyName = '';
    String companyType = '';
    String annualIncome = annualIncomeController.text.trim();

    final prof = selectedProfession.value!;
    if (prof.isPrivateOrGovt) {
      companyName = companyNameController.text.trim();
      companyType = companyTypeController.text.trim();
    } else if (prof.isBusiness) {
      companyName = businessNameController.text.trim();
      companyType = businessTypeController.text.trim();
    } else if (prof.isOthers) {
      companyName = otherProfessionController.text.trim();
    }

    // Format marry_in_community string (e.g. comma-separated IDs or names)
    final marryInCommunityStr = selectedMarryCommunities.isNotEmpty
        ? selectedMarryCommunities.map((c) => c.id.toString()).join(',')
        : selectedCommunity.value!.id.toString();

    final Map<String, dynamic> payload = {
      'name': nameController.text.trim(),
      'gender': selectedGender.value,
      'date_of_birth': dobController.text.trim(),
      'time_of_birth': tobController.text.trim(),
      'place_of_birth': pobController.text.trim(),
      'email': emailController.text.trim(),
      'education_id': selectedEducation.value?.id.toString() ?? '1',
      'profession_id': selectedProfession.value?.id.toString() ?? '1',
      'company_name': companyName,
      'company_type': companyType,
      'annual_income': annualIncome.isEmpty ? '0' : annualIncome,
      'height_feet': selectedHeightFeet.value,
      'height_inch': selectedHeightInch.value,
      'father_name': fatherNameController.text.trim(),
      'mother_name': motherNameController.text.trim(),
      'brother_married': brotherMarried.value.toString(),
      'brother_un_married': brotherUnMarried.value.toString(),
      'sister_married': sisterMarried.value.toString(),
      'sister_un_married': sisterUnMarried.value.toString(),
      'user_address': userAddressController.text.trim(),
      'house_type': houseType.value,
      'user_current_city': userCurrentCityController.text.trim(),
      'contact_name': contactNameController.text.trim(),
      'mobile': mobileController.text.trim(),
      'alternate_contact_name': alternateContactNameController.text.trim(),
      'alternate_mobile_no': alternateMobileNoController.text.trim(),
      'community_id': selectedCommunity.value?.id.toString() ?? '1',
      'gotra_id': selectedGotra.value?.id.toString() ?? '1',
      'marry_in_community': marryInCommunityStr,
      'physical_disablity': physicalDisability.value,
      'married_before': marriedBefore.value,
      'divorce_status': marriedBefore.value == 'Yes' ? divorceStatus.value : '',
      'children_from_prior_marriage': (marriedBefore.value == 'Yes' && childrenFromPriorMarriage.value == 'Yes')
          ? childrenCount.value.toString()
          : '0',
      'children_with': (marriedBefore.value == 'Yes' && childrenFromPriorMarriage.value == 'Yes')
          ? childrenWith.value
          : '',
      'will_marry_same_gotra': willMarrySameGotra.value,
      'is_manglik': isManglik.value,
      'will_marry_manglik': willMarryManglik.value,
      'user_summary': userSummaryController.text.trim(),
    };

    isSubmitting.value = true;

    try {
      final response = await _apiService.registerUser(
        fields: payload,
        fullImage: fullImage.value,
        faceImage: faceImage.value,
      );

      final mobile = mobileController.text.trim();
      final registeredName = nameController.text.trim();
      final int? apiCode = response['code'] is int
          ? response['code'] as int
          : int.tryParse(response['code']?.toString() ?? '');
      final int? httpStatus = response['http_status'] is int
          ? response['http_status'] as int
          : int.tryParse(response['http_status']?.toString() ?? '');
      final String statusText = response['status']?.toString().toLowerCase() ?? '';
      final String respMsgLower = response['message']?.toString().toLowerCase() ?? '';

      bool isSuccess = response['status'] == true ||
          response['success'] == true ||
          statusText == 'success' ||
          statusText == 'pending' ||
          apiCode == 200 ||
          apiCode == 201 ||
          response['response_code'] == 200 ||
          response['response_code'] == 201 ||
          ((httpStatus == 200 || httpStatus == 201) &&
              (apiCode == null || apiCode < 400) &&
              response['errors'] == null) ||
          respMsgLower.contains('success') ||
          respMsgLower.contains('created') ||
          respMsgLower.contains('registered');

      // Fallback DB check: if post-save hook/mailer failed on server, confirm via checkMobile
      if (!isSuccess && mobile.isNotEmpty) {
        try {
          final check = await _apiService.checkMobile(mobile);
          final checkCode = check['code'] is int
              ? check['code'] as int
              : int.tryParse(check['code']?.toString() ?? '');
          if (checkCode == 200 || checkCode == 422 || checkCode == 403) {
            isSuccess = true;
          }
        } catch (_) {}
      }

      isSubmitting.value = false;

      if (isSuccess) {
        final String? respStatus = _apiService.extractProfileStatus(response);

        try {
          final eligibility = await _apiService.checkProfileLoginEligibility(
            mobile,
            persistAuthToken: true,
          );

          if (eligibility['allowed'] == true &&
              eligibility['registered'] == true &&
              eligibility['user'] is UserModel) {
            final user = eligibility['user'] as UserModel;
            if (user.isSuperAdmin || user.isApproved) {
              await SessionManager.instance.saveSession(
                user: user,
                token: eligibility['token']?.toString() ?? ApiClient().authToken,
              );
              Get.offAll(() => VivahHomeScreen(user: user));
              _showCenterPopup(
                title: 'Registration Successful',
                message: 'Welcome to VivahSambandh, ${user.name}! Your profile is Approved.',
                isError: false,
              );
              return;
            }
          }

          final String currentStatus =
              eligibility['status']?.toString() ?? respStatus ?? 'Pending';
          final String statusMsg = (eligibility['message']?.toString().trim().isNotEmpty == true)
              ? eligibility['message'].toString().trim()
              : (response['message']?.toString().trim().isNotEmpty == true
                  ? response['message'].toString().trim()
                  : 'Your profile has been created and is currently pending approval.');

          await SessionManager.instance.savePendingRegistration(
            mobile: mobile,
            name: registeredName,
            status: currentStatus,
            message: statusMsg,
          );

          Get.offAll(
            () => PendingStatusScreen(
              mobile: mobile,
              name: registeredName,
              status: currentStatus,
              statusMessage: statusMsg,
            ),
          );
          _showCenterPopup(
            title: 'Registration Successful',
            message: statusMsg,
            isError: false,
          );
          return;
        } catch (_) {}

        final String fallbackMsg = response['message']?.toString() ??
            'Your profile has been registered and is currently pending approval.';
        await SessionManager.instance.savePendingRegistration(
          mobile: mobile,
          name: registeredName,
          status: respStatus ?? 'Pending',
          message: fallbackMsg,
        );
        Get.offAll(
          () => PendingStatusScreen(
            mobile: mobile,
            name: registeredName,
            status: respStatus ?? 'Pending',
            statusMessage: fallbackMsg,
          ),
        );
        _showCenterPopup(
          title: 'Registration Successful',
          message: fallbackMsg,
          isError: false,
        );
      } else {
        _showCenterPopup(
          title: 'Registration Failed',
          message: response['message']?.toString() ?? 'Could not complete registration. Please try again.',
        );
      }
    } catch (e) {
      isSubmitting.value = false;
      // Double check if profile was saved in DB despite connection/timeout error
      final mobile = mobileController.text.trim();
      final registeredName = nameController.text.trim();
      if (mobile.isNotEmpty) {
        try {
          final check = await _apiService.checkMobile(mobile);
          final checkCode = check['code'] is int
              ? check['code'] as int
              : int.tryParse(check['code']?.toString() ?? '');
          if (checkCode == 200 || checkCode == 422 || checkCode == 403) {
            const msg = 'Your profile has been registered and is currently pending approval.';
            await SessionManager.instance.savePendingRegistration(
              mobile: mobile,
              name: registeredName,
              status: 'Pending',
              message: msg,
            );
            Get.offAll(
              () => PendingStatusScreen(
                mobile: mobile,
                name: registeredName,
                status: 'Pending',
                statusMessage: msg,
              ),
            );
            _showCenterPopup(
              title: 'Registration Successful',
              message: msg,
              isError: false,
            );
            return;
          }
        } catch (_) {}
      }
      _showCenterPopup(
        title: 'Submission Error',
        message: e.toString(),
      );
    }
  }
}
