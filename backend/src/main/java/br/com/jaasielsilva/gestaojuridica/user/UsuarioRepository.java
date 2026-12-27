package br.com.jaasielsilva.gestaojuridica.user;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface UsuarioRepository extends JpaRepository<Usuario, Long> {

    /** Usuario ativo de um tenant especifico (Usuario nao e @TenantId: o tenant e sempre passado explicitamente). */
    Optional<Usuario> findByIdAndTenantIdAndAtivoTrue(Long id, Long tenantId);

    List<Usuario> findByTenantIdAndAtivoTrueOrderByNomeAsc(Long tenantId);

    Optional<Usuario> findByEmail(String email);

    boolean existsByEmail(String email);

    /** Registra o passo TOTP de forma atomica: de varios pedidos simultaneos com o mesmo codigo, so um retorna 1. */
    @Modifying
    @Query("update Usuario u set u.mfaUltimoPasso = :passo, u.atualizadoEm = :agora "
            + "where u.id = :id and u.mfaAtivo = true and (u.mfaUltimoPasso is null or u.mfaUltimoPasso < :passo)")
    int consumirPassoMfa(@Param("id") Long id, @Param("passo") long passo, @Param("agora") Instant agora);
}
