import { PaginatorIntlPtBr } from './paginator-intl';

describe('PaginatorIntlPtBr', () => {
  const intl = new PaginatorIntlPtBr();

  it('mostra o intervalo em portugues, com separador de milhar', () => {
    expect(intl.itemsPerPageLabel).toBe('Itens por página:');
    expect(intl.getRangeLabel(0, 10, 182807)).toBe('1 – 10 de 182.807');
    expect(intl.getRangeLabel(100, 10, 182807)).toBe('1.001 – 1.010 de 182.807');
  });

  it('limita a ultima pagina ao total e trata lista vazia', () => {
    expect(intl.getRangeLabel(2, 10, 25)).toBe('21 – 25 de 25');
    expect(intl.getRangeLabel(0, 10, 0)).toBe('0 de 0');
  });
});
