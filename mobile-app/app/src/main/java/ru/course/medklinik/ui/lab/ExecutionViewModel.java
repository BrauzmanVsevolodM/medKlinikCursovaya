package ru.course.medklinik.ui.lab;

import ru.course.medklinik.data.repository.LabRepository;
import ru.course.medklinik.ui.common.FormViewModel;

public final class ExecutionViewModel extends FormViewModel<Boolean> {
    private final LabRepository repository;
    public String method = "Рентгенография", conclusion = "";
    public int department;
    public ExecutionViewModel(LabRepository repository) {
        this.repository = repository;
    }
    public void save(Long order, Long work) {
        if (work == null) {
            invalid("Выберите своё подразделение");
            return;
        }
        if (method.trim().isEmpty()) {
            invalid("Заполните обязательные поля");
            return;
        }
        if (conclusion.trim().isEmpty()) {
            invalid("Заполните обязательные поля");
            return;
        }
        if (!beginSubmit()) return;
        repository.complete(order, work, method.trim(), conclusion.trim(), submitted(ok -> emit("executed", null)));
    }
}
