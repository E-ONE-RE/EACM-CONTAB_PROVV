@EndUserText.label: 'MDE posting action input'
define abstract entity /eacm/a_mde_post_input
{
  @Consumption.valueHelpDefinition: [{
    entity: {name: '/EACM/R_T001', element: 'Bukrs' }}]
  CompanyCode            : bukrs ;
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
  AgentType              : /eacm/ztpag;
  @Consumption.valueHelpDefinition: [{
    entity: {name: '/EACM/I_TVKO', element: 'Vkorg' }}]
  SalesOrganization      : vkorg;
  CommissionClass        : abap.char(10);
  @EndUserText.label: 'Billing Document'
  BillingDocument        : vbeln;
  @EndUserText.label: 'Billing Document Date From'
  BillingDocumentDateFrom : abap.dats;
  @EndUserText.label: 'Billing Document Date To'
  BillingDocumentDateTo   : abap.dats;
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
