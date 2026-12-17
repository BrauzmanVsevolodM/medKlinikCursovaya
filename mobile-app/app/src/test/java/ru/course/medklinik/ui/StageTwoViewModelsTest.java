package ru.course.medklinik.ui;

import androidx.arch.core.executor.testing.InstantTaskExecutorRule;
import java.time.Clock;
import org.junit.*;
import ru.course.medklinik.data.cache.MemoryCache;
import ru.course.medklinik.data.repository.*;
import ru.course.medklinik.model.*;
import ru.course.medklinik.ui.common.*;
import ru.course.medklinik.ui.registry.*;
import ru.course.medklinik.ui.lab.*;
import static org.junit.Assert.*;

public class StageTwoViewModelsTest {
    @Rule public InstantTaskExecutorRule executor = new InstantTaskExecutorRule();
    private static final class Registry extends RegistryRepository {
        int writes;
        Callback<Account> pending;
        Callback<RegistryData> reading;
        @Override public void registry(Callback<RegistryData> callback) { reading = callback; }
        Registry() { super(null, new MemoryCache(Clock.systemUTC())); }
        @Override public void register(String surname, String name, String patronymic, String birth, String sex, String phone, String email, Callback<Account> cb) {
            writes++;
            pending = cb;
        }
    }
    private static final class Lab extends LabRepository {
        int writes;
        Lab() { super(null, new MemoryCache(Clock.systemUTC())); }
        @Override public void complete(Long order, Long work, String method, String conclusion, Callback<Boolean> cb) { writes++; }
    }
    @Test public void registryRejectsInvalidDateBeforeNetwork() {
        Registry repository = new Registry();
        NewPatientViewModel model = new NewPatientViewModel(repository);
        model.surname = "Иванов";
        model.given = "Иван";
        model.birth = "31.02.2020";
        model.save();
        assertEquals(0, repository.writes);
        assertEquals("error", model.events().getValue().consume().target);
    }
    @Test public void registryRejectsMissingName() {
        Registry repository = new Registry();
        NewPatientViewModel model = new NewPatientViewModel(repository);
        model.birth = "01.02.2020";
        model.save();
        assertEquals(0, repository.writes);
        assertNotNull(model.events().getValue());
    }
    @Test public void registryDoesNotSendTwiceWhilePending() {
        Registry repository = new Registry();
        NewPatientViewModel model = new NewPatientViewModel(repository);
        model.surname = "Иванов";
        model.given = "Иван";
        model.birth = "01.02.2020";
        model.save();
        model.save();
        assertEquals(1, repository.writes);
        assertEquals("Иванов", model.surname);
    }
    @Test public void registryRefreshFailureKeepsDataAndStopsIndicator() {
        Registry repository = new Registry();
        RegistryViewModel model = new RegistryViewModel(repository);
        model.load();
        RegistryData original = RegistryData.fromJson(Json.args());
        repository.reading.onSuccess(original);
        repository.reading.onComplete();
        model.refresh();
        assertTrue(repository.reading.forceRefresh());
        repository.reading.onError(new ru.course.medklinik.data.remote.ApiError(0, "offline"));
        repository.reading.onComplete();
        assertSame(original, model.state().getValue().data);
        assertEquals("refreshError", model.events().getValue().consume().target);
        assertNull(model.events().getValue().consume());
        assertFalse(model.refreshing().getValue());
    }
    @Test public void registryInitialFailureStopsIndicator() {
        Registry repository = new Registry();
        RegistryViewModel model = new RegistryViewModel(repository);
        model.refresh();
        repository.reading.onError(new ru.course.medklinik.data.remote.ApiError(0, "offline"));
        repository.reading.onComplete();
        assertEquals(UiState.Status.ERROR, model.state().getValue().status);
        assertFalse(model.refreshing().getValue());
    }
    @Test public void laboratoryRejectsEmptyConclusion() {
        Lab repository = new Lab();
        ExecutionViewModel model = new ExecutionViewModel(repository);
        model.conclusion = "   ";
        model.save(1L, 2L);
        assertEquals(0, repository.writes);
        assertEquals("error", model.events().getValue().consume().target);
    }
    @Test public void laboratoryRejectsMissingWorkAndMethod() {
        Lab repository = new Lab();
        ExecutionViewModel model = new ExecutionViewModel(repository);
        model.conclusion = "Результат";
        model.save(1L, null);
        assertEquals(0, repository.writes);
        model.method = " ";
        model.save(1L, 2L);
        assertEquals(0, repository.writes);
    }
    @Test public void laboratoryDoesNotSendTwiceWhilePending() {
        Lab repository = new Lab();
        ExecutionViewModel model = new ExecutionViewModel(repository);
        model.conclusion = "Без изменений";
        model.save(1L, 2L);
        model.save(1L, 2L);
        assertEquals(1, repository.writes);
        assertEquals("Без изменений", model.conclusion);
    }
}
