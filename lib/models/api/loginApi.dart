import 'dart:convert';

import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/app/routes/routeNames.dart';
import 'package:finanzas_verdes/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:finanzas_verdes/services/session_http.dart' as http;
import 'package:finanzas_verdes/services/session_manager.dart';
import 'package:finanzas_verdes/services/session_tabs.dart';

Future<bool> loginUserApi({
  required String email,
  required String password,
  String? mfaCode,
}) async {
  final uri = Uri.parse(
    '${Global.baseUrl}login/login',
  );

  try {
    return await fvSession.authTransition(() async {
      final response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
          if (mfaCode != null && mfaCode.isNotEmpty) 'mfa_code': mfaCode,
        }),
      );

      final dynamic decodedBody =
      response.body.isNotEmpty
          ? jsonDecode(response.body)
          : <String, dynamic>{};

      final data =
      decodedBody is Map
          ? Map<String, dynamic>.from(
        decodedBody,
      )
          : <String, dynamic>{};

      if (response.statusCode == 200) {
        final user =
        Map<String, dynamic>.from(
          data['user'],
        );

        final mustChangePassword =
            data['must_change_password'] ==
                true;

        final box = GetStorage();

        final token = data['token'];
        if (token is! String || SessionIdentity.parse(token,user) == null) throw const SessionFailure('La sesión no es válida.');
        // The marker is published before navigation; no other auth transition can interleave.
        fvSession.publishTabToken(token);
        controller.setUser(user);

        await box.write(
          'token',
          data['token'],
        );

        await box.write(
          'user',
          user,
        );

        await box.write(
          'must_change_password',
          mustChangePassword,
        );

        if (mustChangePassword) {
          fvSession.end();
          Get.offAllNamed(
            Routes.changeRequiredPassword,
          );

          return false;
        }

        TextInput.finishAutofillContext();
        fvSession.start(user, data['token'] as String);
        await controller.redirectToAndSave(
          user,
        );

        return false;
      }

      final needsFactor = data['code'] == 'MFA_REQUIRED' || data['code'] == 'MFA_INVALID';
      final message =
          data['error']?.toString() ??
              'No fue posible iniciar sesión';

      Color notificationColor =
          Colors.red;

      if (response.statusCode == 423) {
        notificationColor =
            Colors.orange;
      }

      Get.snackbar(
        'Inicio de sesión',
        message,
        colorText: Colors.white,
        backgroundColor:
        notificationColor,
        snackPosition:
        SnackPosition.BOTTOM,
        margin:
        const EdgeInsets.all(16),
      );
      return needsFactor;
    });
  } catch (error) {

    Get.snackbar(
      'Error de conexión',
      error is SessionTabsBusy || error is SessionFailure ? error.toString() : 'No fue posible comunicarse con el servidor',
      colorText: Colors.white,
      backgroundColor: Colors.red,
      snackPosition:
      SnackPosition.BOTTOM,
      margin:
      const EdgeInsets.all(16),
    );
    return false;
  }
}

Future<void> changeOwnPasswordApi({
  required String currentPassword,
  required String newPassword,
}) async {
  final uri = Uri.parse(
    '${Global.baseUrl}user/me/password',
  );

  final token =
  GetStorage().read('token');

  final response = await http.put(
    uri,
    headers: {
      'Content-Type': 'application/json',
      'Authorization':
      'Bearer $token',
    },
    body: jsonEncode({
      'current_password':
      currentPassword,
      'new_password':
      newPassword,
    }),
  );

  final dynamic decodedBody =
  response.body.isNotEmpty
      ? jsonDecode(response.body)
      : <String, dynamic>{};

  final data =
  decodedBody is Map
      ? Map<String, dynamic>.from(
    decodedBody,
  )
      : <String, dynamic>{};

  if (response.statusCode == 200) {
    return;
  }

  if (response.statusCode == 401) {
    throw Exception(
      data['error'] ??
          'La contraseña actual no es correcta',
    );
  }

  if (response.statusCode == 400) {
    throw Exception(
      data['error'] ??
          'La nueva contraseña no cumple los requisitos',
    );
  }

  if (response.statusCode == 403) {
    throw Exception(
      data['error'] ??
          'No puedes realizar esta operación',
    );
  }

  throw Exception(
    data['error'] ??
        'No fue posible cambiar la contraseña',
  );
}
