package br.com.jaasielsilva.gestaojuridica.auth.throttle;

import br.com.jaasielsilva.gestaojuridica.config.AppProperties;
import br.com.jaasielsilva.gestaojuridica.shared.Hashing;
import br.com.jaasielsilva.gestaojuridica.shared.TooManyRequestsException;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.time.Duration;
import java.time.Instant;
import java.util.Arrays;
import java.util.Comparator;
import java.util.HexFormat;
import java.util.Optional;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.dao.PessimisticLockingFailureException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Controle de tentativas (login, MFA, rotas sensiveis). Cada operacao roda na PROPRIA transacao curta
 * (REQUIRES_NEW) e exige que NAO haja transacao de negocio ativa, para nao segurar duas conexoes ao mesmo tempo.
 */
@Service
public class ThrottleService {

    private final LoginTentativaRepository repo;
    private final AppProperties.Throttle cfg;
    private final TransactionTemplate tx;

    public ThrottleService(LoginTentativaRepository repo, AppProperties props, PlatformTransactionManager tm) {
        this.repo = repo;
        this.cfg = props.throttle();
        this.tx = new TransactionTemplate(tm);
        this.tx.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    public static String emailKey(String scope, String email) {
        return scope + ":email:" + Hashing.sha256Hex(email);
    }

    public static String ipKey(String scope, String ip) {
        return scope + ":ip:" + origem(ip);
    }

    /** Falhas por e-mail vindas da MESMA origem (IP). Por e-mail apenas, qualquer um bloquearia o dono da conta. */
    public static String emailIpKey(String scope, String email, String ip) {
        return scope + ":email-ip:" + Hashing.sha256Hex(email) + ":" + origem(ip);
    }

    public static String userKey(String scope, Long userId) {
        return scope + ":user:" + userId;
    }

    private static String origem(String ip) {
        if (ip == null) {
            return "desconhecido";
        }
        if (ip.indexOf(':') < 0) {
            return ip;
        }
        try {
            byte[] endereco = InetAddress.getByName(ip).getAddress();
            // IPv6: agrupa pelo prefixo /64 (um provedor entrega varios IPs ao mesmo cliente).
            return endereco.length == 16
                    ? HexFormat.of().formatHex(endereco, 0, 8) + "/64"
                    : InetAddress.getByAddress(endereco).getHostAddress();
        } catch (UnknownHostException ex) {
            return ip;
        }
    }

    public void assertNotBlocked(String... keys) {
        Instant now = Instant.now();
        Arrays.stream(keys)
                .flatMap(key -> repo.buscar(key).stream())
                .filter(t -> t.bloqueadoEm(now))
                .map(LoginTentativa::getBloqueadoAte)
                .max(Comparator.naturalOrder())
                .ifPresent(until -> {
                    throw new TooManyRequestsException(Duration.between(now, until).toSeconds() + 1);
                });
    }

    public void hit(String key, int max) {
        contar(key, max);
    }

    /** Conta a tentativa ANTES de avaliar a credencial e ja recusa se estourou — fecha o furo do bypass em paralelo. */
    public void reservar(String key, int max) {
        contar(key, max).ifPresent(ate -> {
            throw new TooManyRequestsException(Duration.between(Instant.now(), ate).toSeconds() + 1);
        });
    }

    private Optional<Instant> contar(String key, int max) {
        try {
            return tx.execute(s -> doHit(key, max));
        } catch (DataIntegrityViolationException | PessimisticLockingFailureException corrida) {
            // Duas requisicoes criaram a mesma chave ao mesmo tempo, ou a limpeza diaria disputou a linha.
            return tx.execute(s -> doHit(key, max));
        }
    }

    public void consume(String key, int max) {
        hit(key, max);
        assertNotBlocked(key);
    }

    public void reset(String key) {
        tx.executeWithoutResult(s -> repo.buscarParaAtualizar(key).ifPresent(t -> t.reiniciarJanela(Instant.now())));
    }

    public int maxLoginPerEmail() {
        return cfg.maxLoginPerEmail();
    }

    public int maxLoginPerEmailTotal() {
        return cfg.maxLoginPerEmailTotal();
    }

    public int maxLoginPerIp() {
        return cfg.maxLoginPerIp();
    }

    public int maxSensitivePerIp() {
        return cfg.maxSensitivePerIp();
    }

    private Optional<Instant> doHit(String key, int max) {
        Instant now = Instant.now();
        LoginTentativa t = repo.buscarParaAtualizar(key).orElseGet(() -> repo.saveAndFlush(new LoginTentativa(key, now)));
        if (t.bloqueadoEm(now)) {
            return Optional.of(t.getBloqueadoAte());
        }
        if (t.getJanelaInicio().plus(Duration.ofMinutes(cfg.windowMinutes())).isBefore(now)) {
            t.reiniciarJanela(now);
        }
        t.incrementar();
        if (t.getTentativas() >= max) {
            t.bloquearAte(now.plus(Duration.ofMinutes(cfg.lockMinutes())));
        }
        return Optional.empty();
    }
}
