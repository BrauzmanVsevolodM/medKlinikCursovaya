package ru.course.medklinik.data.remote;

import android.content.Context;
import android.content.SharedPreferences;
import android.net.ConnectivityManager;
import android.net.LinkProperties;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.RouteInfo;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.InterfaceAddress;
import java.net.NetworkInterface;
import java.net.Proxy;
import java.net.SocketTimeoutException;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import java.security.cert.CertificateFactory;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.concurrent.ExecutorCompletionService;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import javax.net.ssl.HttpsURLConnection;
import javax.net.ssl.SSLContext;
import javax.net.ssl.SSLHandshakeException;
import javax.net.ssl.SSLPeerUnverifiedException;
import javax.net.ssl.SSLSocketFactory;
import javax.net.ssl.TrustManagerFactory;
import org.json.JSONObject;
import ru.course.medklinik.R;
import ru.course.medklinik.data.Session;

public final class ClinicApi {
    private static final String SERVER_IDENTITY = "medklinik.lan";
    public interface Result {
        void accept(JSONObject data);
    }
    public interface Failure {
        void accept(int status, String message);
    }
    private final ExecutorService executor = Executors.newSingleThreadExecutor();
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final Context context;
    private final ConnectivityManager connectivity;
    private final SharedPreferences settings;
    private SSLSocketFactory socketFactory;
    private final Set<HttpsURLConnection> connections = new HashSet<>();
    private volatile ExecutorService discovery;
    private volatile boolean closed;
    private final Session session;
    public ClinicApi(Context context, Session session) {
        this.session = session;
        this.context = context.getApplicationContext();
        connectivity = this.context.getSystemService(ConnectivityManager.class);
        settings = this.context.getSharedPreferences("clinic", Context.MODE_PRIVATE);
    }
    public String serverAddress() {
        return settings.getString("server_address", context.getString(R.string.clinic_server_address));
    }
    public boolean saveServerAddress(String address) {
        if (!address.matches("(?:[0-9]{1,3}\\.){3}[0-9]{1,3}")) return false;
        String[] parts = address.split("\\.");
        int first = Integer.parseInt(parts[0]), second = Integer.parseInt(parts[1]);
        if (first != 10 && !(first == 172 && second >= 16 && second <= 31) && !(first == 192 && second == 168)) return false;
        for (String part : parts) {
            int value = Integer.parseInt(part);
            if (value > 255 || !part.equals(Integer.toString(value))) return false;
        }
        settings.edit().putString("server_address", address).apply();
        return true;
    }
    private synchronized SSLSocketFactory serverSocketFactory() throws Exception {
        if (socketFactory == null) {
            KeyStore store = KeyStore.getInstance(KeyStore.getDefaultType());
            store.load(null, null);
            try (InputStream input = context.getResources().openRawResource(R.raw.clinic_server)) {
                store.setCertificateEntry("clinic", CertificateFactory.getInstance("X.509").generateCertificate(input));
            }
            TrustManagerFactory trust = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());
            trust.init(store);
            SSLContext tls = SSLContext.getInstance("TLS");
            tls.init(null, trust.getTrustManagers(), null);
            socketFactory = tls.getSocketFactory();
        }
        return socketFactory;
    }
    @SuppressWarnings("deprecation") private Network localNetwork(InetAddress address) {
        Network selected = null;
        int bestPrefix = 0;
        for (Network network : connectivity.getAllNetworks()) {
            NetworkCapabilities capabilities = connectivity.getNetworkCapabilities(network);
            if (capabilities == null || !capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) continue;
            LinkProperties properties = connectivity.getLinkProperties(network);
            if (properties == null) continue;
            for (RouteInfo route : properties.getRoutes()) {
                int prefix = route.getDestination().getPrefixLength();
                InetAddress gateway = route.getGateway();
                if ((gateway == null || gateway.isAnyLocalAddress()) && prefix > bestPrefix && route.matches(address)) {
                    selected = network;
                    bestPrefix = prefix;
                }
            }
        }
        return selected;
    }
    private HttpsURLConnection openConnection(String address, String route) throws Exception {
        URL url = new URL("https", address, 9443, "/api/" + route);
        Network network = localNetwork(InetAddress.getByName(address));
        HttpsURLConnection connection = (HttpsURLConnection) (network == null ? url.openConnection(Proxy.NO_PROXY) : network.openConnection(url, Proxy.NO_PROXY));
        connection.setSSLSocketFactory(serverSocketFactory());
        connection.setHostnameVerifier((host, session) -> HttpsURLConnection.getDefaultHostnameVerifier().verify(SERVER_IDENTITY, session));
        connection.setInstanceFollowRedirects(false);
        synchronized (connections) {
            if (closed) {
                connection.disconnect();
                throw new IOException("Clinic API closed");
            }
            connections.add(connection);
        }
        return connection;
    }
    private void disconnect(HttpsURLConnection connection) {
        if (connection == null) return;
        connection.disconnect();
        synchronized (connections) {
            connections.remove(connection);
        }
    }
    private List<String> localAddresses() throws Exception {
        Set<String> own = new HashSet<>(), candidates = new HashSet<>();
        var interfaces = NetworkInterface.getNetworkInterfaces();
        if (interfaces == null) return new ArrayList<>();
        for (NetworkInterface network : Collections.list(interfaces)) {
            for (InterfaceAddress entry : network.getInterfaceAddresses()) if (entry.getAddress() instanceof Inet4Address) own.add(entry.getAddress().getHostAddress());
            String name = network.getName().toLowerCase(Locale.ROOT);
            if (!network.isUp() || network.isLoopback() || network.isVirtual() || name.matches("(?:rmnet|ccmni|tun|ppp|xfrm).*")) continue;
            for (InterfaceAddress entry : network.getInterfaceAddresses()) {
                InetAddress address = entry.getAddress();
                int prefix = entry.getNetworkPrefixLength();
                if (!(address instanceof Inet4Address) || !address.isSiteLocalAddress() || prefix < 24 || prefix > 30) continue;
                byte[] bytes = address.getAddress();
                int ip = 0;
                for (byte b : bytes) ip = (ip << 8) | (b & 255);
                int base = ip & (-1 << (32 - prefix));
                int size = 1 << (32 - prefix);
                for (int host = 1; host < size - 1; host++) {
                    int target = base + host;
                    candidates.add(((target >>> 24) & 255) + "." + ((target >>> 16) & 255) + "." + ((target >>> 8) & 255) + "." + (target & 255));
                }
            }
        }
        candidates.removeAll(own);
        return new ArrayList<>(candidates);
    }
    private String probe(String address, long deadline, Set<HttpsURLConnection> probes, ExecutorService pool) {
        HttpsURLConnection connection = null;
        try {
            if (closed || pool.isShutdown() || Thread.currentThread().isInterrupted() || System.nanoTime() >= deadline) return null;
            connection = openConnection(address, "health");
            synchronized (probes) {
                if (closed || pool.isShutdown() || System.nanoTime() >= deadline) return null;
                probes.add(connection);
            }
            connection.setConnectTimeout(500);
            connection.setReadTimeout(500);
            connection.setRequestMethod("GET");
            connection.connect();
            if (connection.getResponseCode() != 200) return null;
            try (InputStream input = connection.getInputStream()) {
                ByteArrayOutputStream utf8 = new ByteArrayOutputStream();
                byte[] buffer = new byte[1024];
                int count;
                while ((count = input.read(buffer)) != -1) {
                    if (closed || System.nanoTime() >= deadline || utf8.size() + count > 8192) return null;
                    utf8.write(buffer, 0, count);
                }
                JSONObject health = new JSONObject(new String(utf8.toByteArray(), StandardCharsets.UTF_8));
                return Boolean.TRUE.equals(health.opt("ok")) ? address : null;
            }
        }
        catch (Exception ignored) {
            return null;
        }
        finally {
            disconnect(connection);
            synchronized (probes) {
                probes.remove(connection);
            }
        }
    }
    private String findServer() {
        long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(8);
        ExecutorService pool = Executors.newFixedThreadPool(32);
        Set<HttpsURLConnection> probes = new HashSet<>();
        discovery = pool;
        try {
            List<String> addresses = localAddresses();
            ExecutorCompletionService<String> results = new ExecutorCompletionService<>(pool);
            for (String address : addresses) {
                if (closed || System.nanoTime() >= deadline) break;
                results.submit(() -> probe(address, deadline, probes, pool));
            }
            for (int left = addresses.size(); left > 0 && !closed; left--) {
                long remaining = deadline - System.nanoTime();
                if (remaining <= 0) break;
                Future<String> result = results.poll(remaining, TimeUnit.NANOSECONDS);
                if (result == null) break;
                String address = result.get();
                if (address != null && !closed && System.nanoTime() < deadline && saveServerAddress(address)) return address;
            }
        }
        catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
        catch (Exception e) {
            Log.w("ClinicApi", "Server discovery failed", e);
        }
        finally {
            pool.shutdownNow();
            List<HttpsURLConnection> pending;
            synchronized (probes) {
                pending = new ArrayList<>(probes);
                probes.clear();
            }
            for (HttpsURLConnection connection : pending) disconnect(connection);
            discovery = null;
        }
        return null;
    }
    public void post(String route, JSONObject payload, Result onResult, Failure onError) {
        String auth = session.token();
        if (closed) return;
        executor.execute(() -> {
            String address = serverAddress();
            HttpsURLConnection connection = null;
            boolean searchFailed = false;
            try {
                byte[] bytes = payload.toString().getBytes(StandardCharsets.UTF_8);
                for (int attempt = 0; attempt < 2; attempt++) {
                    connection = openConnection(address, route);
                    connection.setConnectTimeout(3000);
                    connection.setReadTimeout(18000);
                    connection.setRequestMethod("POST");
                    connection.setRequestProperty("Content-Type", "application/json; charset=utf-8");
                    if (!auth.isEmpty()) connection.setRequestProperty("Authorization", auth);
                    connection.setDoOutput(true);
                    connection.setFixedLengthStreamingMode(bytes.length);
                    try {
                        connection.connect();
                        break;
                    }
                    catch (IOException e) {
                        disconnect(connection);
                        connection = null;
                        if (attempt != 0 || closed) throw e;
                        String found = findServer();
                        if (found == null) {
                            searchFailed = true;
                            throw e;
                        }
                        address = found;
                    }
                }
                try (var stream = connection.getOutputStream()) {
                    stream.write(bytes);
                }
                int status = connection.getResponseCode();
                try (InputStream input = status < 400 ? connection.getInputStream() : connection.getErrorStream()) {
                    ByteArrayOutputStream utf8 = new ByteArrayOutputStream();
                    byte[] buffer = new byte[4096];
                    int count;
                    if (input != null) while ((count = input.read(buffer)) != -1) utf8.write(buffer, 0, count);
                    JSONObject response = new JSONObject(new String(utf8.toByteArray(), StandardCharsets.UTF_8));
                    if (status < 400) ui.post(() -> onResult.accept(response));
                    else ui.post(() -> onError.accept(status, response.optString("error", "Ошибка сервера")));
                }
            }
            catch (Exception e) {
                Log.w("ClinicApi", "Clinic request failed", e);
                String message = searchFailed ? "Сервер не найден. Проверьте, что ноутбук включён и подключён к той же сети" : e instanceof SSLHandshakeException || e instanceof SSLPeerUnverifiedException ? "Не удалось подтвердить сертификат учебного сервера" : e instanceof SocketTimeoutException ? "Сервер по адресу " + address + " не ответил вовремя. Проверьте, что ноутбук включён и подключён к той же сети" : "Нет связи с сервером по адресу " + address + ". Проверьте, что ноутбук включён и подключён к той же сети";
                if (!closed) ui.post(() -> onError.accept(0, message));
            }
            finally {
                disconnect(connection);
            }
        });
    }
    public void close() {
        closed = true;
        executor.shutdownNow();
        ExecutorService pool = discovery;
        if (pool != null) pool.shutdownNow();
        List<HttpsURLConnection> pending;
        synchronized (connections) {
            pending = new ArrayList<>(connections);
            connections.clear();
        }
        new Thread(() -> {
            for (HttpsURLConnection connection : pending) connection.disconnect();
        }).start();
        ui.removeCallbacksAndMessages(null);
    }
}
