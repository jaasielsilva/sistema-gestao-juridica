import { Injectable } from '@angular/core';
import { MatPaginatorIntl } from '@angular/material/paginator';
import { formatInteiro } from '../../shared/br-format';

/** Textos da paginação do Angular Material em português. */
@Injectable()
export class PaginatorIntlPtBr extends MatPaginatorIntl {
  override itemsPerPageLabel = 'Itens por página:';
  override firstPageLabel = 'Primeira página';
  override previousPageLabel = 'Página anterior';
  override nextPageLabel = 'Próxima página';
  override lastPageLabel = 'Última página';

  override getRangeLabel = (page: number, pageSize: number, length: number): string => {
    if (length === 0 || pageSize === 0) return `0 de ${formatInteiro(length)}`;
    const inicio = page * pageSize + 1;
    const fim = Math.min((page + 1) * pageSize, length);
    return `${formatInteiro(inicio)} – ${formatInteiro(fim)} de ${formatInteiro(length)}`;
  };
}
