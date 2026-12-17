package ru.course.medklinik.ui.doctor;

import android.os.Bundle;
import android.text.InputType;
import android.widget.EditText;
import android.widget.Spinner;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.DiagnosisOption;
import ru.course.medklinik.model.ServiceOption;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class FinishVisitFragment extends BaseFragment {
    private EditText resultField;
    @Override protected boolean validation(ru.course.medklinik.data.remote.ApiError error) {
        if (!"Введите результат".equals(error.message) || resultField == null) return false;
        resultField.requestFocus();
        resultField.setError(error.message);
        return true;
    }
    @Override public void onDestroyView() {
        resultField = null;
        super.onDestroyView();
    }
    public static FinishVisitFragment newInstance(Appointment appointment) {
        FinishVisitFragment f = new FinishVisitFragment();
        Bundle b = new Bundle();
        b.putSerializable("appointment", appointment);
        f.setArguments(b);
        return f;
    }
    @Override protected void render() {
        VisitViewModel model = shared(VisitViewModel.class);
        model.init((Appointment)requireArguments().getSerializable("appointment"));
        events(model);
        screen("Заключение врача", true, "");
        person(body, name(model.appointment), "Карта № "+model.appointment.card_number);
        space(body, 12);
        bind(model.state(), a-> {
        }, null);
        bind(model.options(), options-> {
            heading(body, "Диагноз");
            Spinner diagnoses = choice("МКБ-10", options.diagnoses, x->x.icd_code+" · "+x.name, true);
            heading(body, "Назначение");
            Spinner services = choice("Исследование", options.services, x->x.name, true);
            diagnoses.setSelection(model.diagnosisIndex(options));
            services.setSelection(model.serviceIndex(options));
            pick(diagnoses, () -> {
                DiagnosisOption value = selected(diagnoses, options.diagnoses);
                model.diagnosis = value == null ? null : value.diagnosis_id;
            });
            pick(services, () -> {
                ServiceOption value = selected(services, options.services);
                model.service = value == null ? null : value.service_id;
            });
            EditText recommendations = field(body, "Рекомендации", model.recommendations, InputType.TYPE_CLASS_TEXT, true);
            EditText summary = field(body, "Результат приёма", model.summary, InputType.TYPE_CLASS_TEXT, true);
            resultField = summary;
            watch(recommendations, ()->model.recommendations = val(recommendations));
            watch(summary, ()->model.summary = val(summary));
            footer("Сохранить и завершить приём", ()-> {
                DiagnosisOption diagnosis = selected(diagnoses, options.diagnoses);
                ServiceOption service = selected(services, options.services);
                model.finish(val(recommendations), val(summary), diagnosis==null?null:diagnosis.diagnosis_id, service==null?null:service.service_id);
            });
        }, this::render);
        if (model.options().getValue() == null || model.options().getValue().status == ru.course.medklinik.ui.common.UiState.Status.ERROR) model.loadOptions();
    }
}
