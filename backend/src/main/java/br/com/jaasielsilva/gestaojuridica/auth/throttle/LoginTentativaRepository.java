package br.com.jaasielsilva.gestaojuridica.auth.throttle;

import java.time.Instant;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface LoginTentativaRepository extends JpaRepository<LoginTentativa, Long> {

    /**
     * Busca por chave usando CAST para VARCHAR: a coluna e VARCHAR e o driver manda NVARCHAR; sem o CAST o
     * SQL Server ignora o indice e bloqueia linhas de outras chaves, podendo gerar deadlock sob concorrencia.
     */
    @Query(value = "SELECT * FROM dbo.login_tentativa WHERE chave = CAST(:chave AS VARCHAR(200))", nativeQuery = true)
    Optional<LoginTentativa> buscar(@Param("chave") String chave);

    @Query(value = "SELECT * FROM dbo.login_tentativa WITH (UPDLOCK, ROWLOCK) "
            + "WHERE chave = CAST(:chave AS VARCHAR(200))", nativeQuery = true)
    Optional<LoginTentativa> buscarParaAtualizar(@Param("chave") String chave);

    @Modifying
    @Query("delete from LoginTentativa t where t.janelaInicio < :limite and (t.bloqueadoAte is null or t.bloqueadoAte < :agora)")
    int apagarAntigas(@Param("limite") Instant limite, @Param("agora") Instant agora);
}
