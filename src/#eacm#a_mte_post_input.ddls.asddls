@EndUserText.label: 'MTE posting action input'
define abstract entity /EACM/A_MTE_POST_INPUT
{
  @Consumption.valueHelpDefinition: [{
    entity: {name: '/EACM/R_T001', element: 'Bukrs' }}]
  CompanyCode            : bukrs;
  @EndUserText.label: 'Test'
  TestRun                : abap_boolean;
  @EndUserText.label: 'Test with job'
  TestWithJob            : abap_boolean;
  DocumentDate           : bldat;
  PostingDate            : budat;
  AccountingDocumentType : blart;
  @EndUserText.label: 'Currency as of document date'
  UseDocumentDateRate    : abap_boolean;
  @Consumption.valueHelpDefinition: [{
    entity: {name: '/EACM/I_ZPRAA', element: 'Zcdaz' }}]
  Agent                  : /eacm/zcdaz;
  @Consumption.valueHelpDefinition: [{
    entity: {name: '/EACM/I_ZPR02', element: 'Ztpag' }}]
  //@EndUserText.label: 'Tipo agente'
  AgentType              : /eacm/ztpag;
  @Consumption.valueHelpDefinition: [{
    entity: {name: '/EACM/I_TVKO', element: 'Vkorg' }}]
  SalesOrganization      : vkorg;
  @EndUserText.label: 'Commission Class'
  CommissionClass        : /eacm/zclpr;
//  BillingDocument        : abap.char(10);
  @EndUserText.label: 'Billing Document'
  BillingDocument        : vbeln;
  @EndUserText.label: 'Facsimile Period'
  FacsimilePeriod        : abap.char(6);
//  @Consumption.valueHelpDefinition: [{
//    entity: {name: '/EACM/I_ZPR43', element: 'Zfratt' }}]
//  AssignmentRule         : abap.char(10);
//  AssignmentReference    : abap.char(18);
//  TextRule               : abap.char(10);
//  ItemText               : abap.char(50);
    @Consumption.valueHelpDefinition: [{
    entity: {name: '/EACM/I_ZPR43', element: 'Zfratt' }}]
  AssignmentRule         : /eacm/zfratt;
  @EndUserText.label: 'Assignment'
  AssignmentReference    : abap.char(18);
  @EndUserText.label: 'Position text formatting'
  TextRule               : /eacm/zfratt;
  @EndUserText.label: 'Document Pos.Text'
  ItemText               : abap.char(50);
}
