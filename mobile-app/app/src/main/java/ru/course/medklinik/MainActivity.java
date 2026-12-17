package ru.course.medklinik;

import android.os.Bundle;
import android.view.View;
import android.view.WindowInsetsController;
import android.widget.FrameLayout;
import androidx.fragment.app.Fragment;
import ru.course.medklinik.ui.auth.LoginFragment;
import ru.course.medklinik.ui.common.Navigator;
import static ru.course.medklinik.ui.common.Formats.*;

public final class MainActivity extends androidx.fragment.app.FragmentActivity implements Navigator {
    private static final int CONTAINER = 0x4d560001;
    @Override public void onCreate(Bundle state) {
        boolean restore = state != null && (((MedApp)getApplication()).session.isLoggedIn() || getLastNonConfigurationInstance() != null);
        super.onCreate(restore ? state : null);
        FrameLayout host = new FrameLayout(this);
        host.setId(CONTAINER);
        setContentView(host);
        configureSystemBars();
        if (android.os.Build.VERSION.SDK_INT >= 33) getOnBackInvokedDispatcher().registerOnBackInvokedCallback(android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::back);
        if (!restore) openRoot(new LoginFragment());
    }
    public void open(Fragment fragment) {
        getSupportFragmentManager().beginTransaction().replace(CONTAINER, fragment).addToBackStack(null).commit();
    }
    public void openRoot(Fragment fragment) {
        if (fragment instanceof LoginFragment) getViewModelStore().clear();
        getSupportFragmentManager().popBackStack(null, androidx.fragment.app.FragmentManager.POP_BACK_STACK_INCLUSIVE);
        getSupportFragmentManager().beginTransaction().replace(CONTAINER, fragment).commit();
    }
    public void back() {
        if (getSupportFragmentManager().popBackStackImmediate()) return;
        MedApp app = (MedApp)getApplication();
        if (app.session.isLoggedIn()) {
            app.auth.logout();
            openRoot(new LoginFragment());
        }
        else finish();
    }
    @android.annotation.SuppressLint("GestureBackNavigation") @Override public void onBackPressed() {
        back();
    }
    private void configureSystemBars() {
        View decor = getWindow().getDecorView();
        if (android.os.Build.VERSION.SDK_INT >= 30) {
            getWindow().setDecorFitsSystemWindows(false);
            int lightBars = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            decor.post(() -> {
                WindowInsetsController controller = decor.getWindowInsetsController();
                if (controller != null) controller.setSystemBarsAppearance(lightBars, lightBars);
            });
        }
        else {
            decor.setSystemUiVisibility(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
            getWindow().setStatusBarColor(0xffffffff);
            getWindow().setNavigationBarColor(0xffffffff);
        }
    }
}
