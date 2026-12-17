package ru.course.medklinik.ui.auth;

import android.app.AlertDialog;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.widget.EditText;
import android.widget.LinearLayout;
import ru.course.medklinik.BuildConfig;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class LoginFragment extends BaseFragment {
    private void addDemoAccounts() {
        heading(body, "Учебные аккаунты");
        demoRow("Александр Морозов\nпациент", "morozov_a", "PATIENT", "Наталья Соколова\nпациентка", "sokolova_n", "PATIENT");
        demoRow("Анна Иванова\nврач", "ivanova_a", "DOCTOR", "Вера Николаева\nрегистратура", "nikolaeva_v", "REGISTRAR");
        demoRow("Светлана Новикова\nлаборатория", "novikova_s", "LAB", "Максим Широков\nадминистратор", "shirokov_m", "ADMIN");
    }
    private void demoRow(String firstLabel, String firstLogin, String firstRole, String secondLabel, String secondLogin, String secondRole) {
        LinearLayout row = row();
        weight(row, button(firstLabel, 2, ()->signIn(firstLogin, BuildConfig.DEMO_PASSWORD, "PATIENT".equals(firstRole), firstRole)));
        gap(row, 8);
        weight(row, button(secondLabel, 2, ()->signIn(secondLogin, BuildConfig.DEMO_PASSWORD, "PATIENT".equals(secondRole), secondRole)));
        add(body, row);
        space(body, 8);
    }
    private void editServerAddress() {
        LinearLayout form = column();
        pad(form, 20, 12);
        EditText address = field(form, "IP-адрес ноутбука", model.serverAddress(), InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_URI, false);
        AlertDialog dialog = new AlertDialog.Builder(requireContext()).setTitle("Подключение по Wi-Fi").setView(form).setNegativeButton("Отмена", null).setPositiveButton("Сохранить", null).create();
        dialog.setOnShowListener(ignored->dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v-> {
            if (!model.saveServerAddress(val(address))) {
                address.setError("Введите локальный IPv4-адрес ноутбука");
                return;
            }
            dialog.dismiss();
        }));
        dialog.show();
    }
    private LoginViewModel model;
    private void signIn(String login, String password, boolean patient, String preferred) {
        View focus = requireActivity().getCurrentFocus();
        if (focus != null) requireContext().getSystemService(android.view.inputmethod.InputMethodManager.class).hideSoftInputFromWindow(focus.getWindowToken(), 0);
        model.login(login, password, patient, preferred);
    }
    @Override protected void render() {
        model = vm(LoginViewModel.class);
        events(model);
        screen("", false, "");
        space(body, 12);
        LinearLayout badge = row();
        badge.setGravity(Gravity.CENTER);
        badge.setBackground(shape(SOFT, 0, 8));
        badge.addView(icon("activity", BRAND, null), new LinearLayout.LayoutParams(dp(27), dp(27)));
        body.addView(badge, new LinearLayout.LayoutParams(dp(52), dp(52)));
        space(body, 12);
        label(body, "Моя медицина", 28, INK, true);
        space(body, 8);
        if (BuildConfig.DEBUG)addDemoAccounts();
        heading(body, "Вход по логину и паролю");
        segment(body, new String[] {
            "Пациент", "Сотрудник"
        }, model.staffLogin?1:0, i-> {
            model.staffLogin = i==1;
            render();
        });
        EditText login = field(body, "Логин", "", InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD, false);
        EditText password = field(body, "Пароль", "", InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_PASSWORD, false);
        action(body, model.staffLogin?"Войти сотрудником":"Войти в кабинет", 0, ()-> {
            if (val(login).isEmpty()||password.length()==0) {
                login.requestFocus();
                login.setError("Введите логин и пароль");
                return;
            }
            signIn(val(login), password.getText().toString(), !model.staffLogin, null);
        });
        action(body, "Адрес сервера", 1, this::editServerAddress);
        bind(model.state(), r -> {
        }, null);
    }
}
