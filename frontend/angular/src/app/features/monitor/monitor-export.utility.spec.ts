import { buildExportCsv } from './monitor-export.utility';

describe('buildExportCsv', () => {
  it('leaves the numbers of a table blank if the database does not count it', () => {
    const idle = { table_name: 'idle', reads: 0, creates: 0, updates: 0, deletes: 0, total: 0 };
    const csv = buildExportCsv([
      { row: { ...idle, table_name: 'customer', reads: 5, total: 5 }, pinned: false, rowSeverity: 'warning' },
      { row: idle, pinned: false, rowSeverity: null },
      { row: { ...idle, table_name: 'order', counted: false }, pinned: false, rowSeverity: null }
    ]);

    expect(csv.split('\n')).toEqual([
      'table_name,reads,creates,updates,deletes,total,threshold_status',
      'customer,5,0,0,0,5,warning',
      'idle,0,0,0,0,0,none',
      'order,,,,,,none'
    ]);
  });

  it.each([
    ['=1+1', "'=1+1"],
    ['@SUM(A1)', "'@SUM(A1)"],
    ['=HYPERLINK("http://a","b")', `"'=HYPERLINK(""http://a"",""b"")"`],
    ['order-line', 'order-line'],
    ['a,"b"', '"a,""b"""']
  ])('writes the table name %s as plain text', (tableName, expected) => {
    const row = { table_name: tableName, reads: 1, creates: 0, updates: 0, deletes: 0, total: 1 };

    expect(buildExportCsv([{ row, pinned: false, rowSeverity: null }])).toBe(
      `table_name,reads,creates,updates,deletes,total,threshold_status\n${expected},1,0,0,0,1,none`
    );
  });
});
